use domain::{
    ids::CandidateId,
    round::Round,
    tally::{Blanks, Contender, Count, Duel, rank},
};
use jiff::{Timestamp, civil::Date};
use jiff_sqlx::ToSqlx;
use sqlx::{PgPool, Postgres, Transaction};

/// What a closing did.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Closure {
    Closed,
    AlreadyClosed,
}

/// The round to close.
#[derive(Debug, Clone, Copy)]
pub struct Closing<'a> {
    pub day: Date,
    pub round: Round,
    pub at: Timestamp,
    pub duel: Option<&'a Duel>,
}

/// Closes a round in one transaction: applies the renewals, freezes the
/// totals, the candidates' and the blanks', and, for a first round, fixes the
/// duel among the candidates. Closing twice is harmless.
///
/// # Errors
///
/// Fails if the database is unreachable. Nothing is then written.
pub async fn close_round(pool: &PgPool, closing: &Closing<'_>) -> Result<Closure, sqlx::Error> {
    let mut transaction = pool.begin().await?;
    let marked = sqlx::query!(
        "INSERT INTO round_closures (day, round, closed_at) VALUES ($1, $2, $3)
         ON CONFLICT (day, round) DO NOTHING",
        closing.day.to_sqlx(),
        closing.round.number(),
        closing.at.to_sqlx(),
    )
    .execute(&mut *transaction)
    .await?;
    if marked.rows_affected() == 0 {
        return Ok(Closure::AlreadyClosed);
    }

    apply_renewals(&mut transaction, closing).await?;
    let counts = freeze_results(&mut transaction, closing).await?;
    if closing.round == Round::First {
        fix_duel(&mut transaction, closing.day, &counts).await?;
    }
    transaction.commit().await?;
    Ok(Closure::Closed)
}

/// A daily second round only renews a vote for a candidate of the duel. A
/// blank vote is on every ballot, so it is always renewed.
async fn apply_renewals(
    transaction: &mut Transaction<'_, Postgres>,
    closing: &Closing<'_>,
) -> Result<(), sqlx::Error> {
    let allowed: Option<Vec<String>> = match closing.round {
        Round::First => None,
        Round::Second => Some(closing.duel.map_or_else(Vec::new, |duel| {
            vec![
                duel.first.as_str().to_owned(),
                duel.second.as_str().to_owned(),
            ]
        })),
    };
    sqlx::query!(
        "INSERT INTO votes (voter_key, day, round, candidate_id, voted_at, origin)
         SELECT r.voter_key, $1, $2, r.candidate_id, $3, 'renewed'
         FROM renewals r
         LEFT JOIN candidates c ON c.id = r.candidate_id
         WHERE r.ends_on >= $1
           AND (r.candidate_id IS NULL
                OR (c.active AND ($4::text[] IS NULL OR r.candidate_id = ANY($4))))
         ON CONFLICT (voter_key, day, round) DO NOTHING",
        closing.day.to_sqlx(),
        closing.round.number(),
        closing.at.to_sqlx(),
        allowed.as_deref(),
    )
    .execute(&mut **transaction)
    .await
    .map(|_| ())
}

/// Stores the totals of the round and returns the candidates' ones. The blank
/// votes, which have no candidate, are stored apart.
async fn freeze_results(
    transaction: &mut Transaction<'_, Postgres>,
    closing: &Closing<'_>,
) -> Result<Vec<Count>, sqlx::Error> {
    let rows = sqlx::query!(
        "SELECT candidate_id,
                count(*) FILTER (WHERE origin = 'direct') AS \"direct!\",
                count(*) FILTER (WHERE origin = 'renewed') AS \"renewed!\"
         FROM votes WHERE day = $1 AND round = $2
         GROUP BY candidate_id",
        closing.day.to_sqlx(),
        closing.round.number(),
    )
    .fetch_all(&mut **transaction)
    .await?;

    let mut counts = Vec::with_capacity(rows.len());
    for row in rows {
        if let Some(candidate) = row.candidate_id {
            let count = Count {
                candidate: CandidateId::new(candidate),
                direct: row.direct,
                renewed: row.renewed,
            };
            freeze_count(transaction, closing, &count).await?;
            counts.push(count);
        } else {
            let blanks = Blanks {
                direct: row.direct,
                renewed: row.renewed,
            };
            freeze_blanks(transaction, closing, blanks).await?;
        }
    }
    Ok(counts)
}

async fn freeze_count(
    transaction: &mut Transaction<'_, Postgres>,
    closing: &Closing<'_>,
    count: &Count,
) -> Result<(), sqlx::Error> {
    sqlx::query!(
        "INSERT INTO round_results (day, round, candidate_id, direct_votes, renewed_votes)
         VALUES ($1, $2, $3, $4, $5)",
        closing.day.to_sqlx(),
        closing.round.number(),
        count.candidate.as_str(),
        count.direct,
        count.renewed,
    )
    .execute(&mut **transaction)
    .await
    .map(|_| ())
}

async fn freeze_blanks(
    transaction: &mut Transaction<'_, Postgres>,
    closing: &Closing<'_>,
    blanks: Blanks,
) -> Result<(), sqlx::Error> {
    sqlx::query!(
        "INSERT INTO round_blanks (day, round, direct_votes, renewed_votes)
         VALUES ($1, $2, $3, $4)",
        closing.day.to_sqlx(),
        closing.round.number(),
        blanks.direct,
        blanks.renewed,
    )
    .execute(&mut **transaction)
    .await
    .map(|_| ())
}

async fn fix_duel(
    transaction: &mut Transaction<'_, Postgres>,
    day: Date,
    counts: &[Count],
) -> Result<(), sqlx::Error> {
    let contenders: Vec<Contender> =
        sqlx::query!("SELECT id, name, birth_date FROM candidates WHERE active")
            .fetch_all(&mut **transaction)
            .await?
            .into_iter()
            .map(|row| Contender {
                id: CandidateId::new(row.id),
                name: row.name,
                birth_date: row.birth_date.to_jiff(),
            })
            .collect();

    if let Some(duel) = Duel::from_ranking(&rank(&contenders, counts)) {
        sqlx::query!(
            "INSERT INTO duels (day, first_id, second_id) VALUES ($1, $2, $3)",
            day.to_sqlx(),
            duel.first.as_str(),
            duel.second.as_str(),
        )
        .execute(&mut **transaction)
        .await?;
    }
    Ok(())
}

/// A round that has closed, even if nobody voted.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct ClosedRound {
    pub day: Date,
    pub round: Round,
}

/// Every closed round, oldest first.
///
/// # Errors
///
/// Fails if the database is unreachable.
pub async fn closed_rounds(pool: &PgPool) -> Result<Vec<ClosedRound>, sqlx::Error> {
    let rows = sqlx::query!("SELECT day, round FROM round_closures ORDER BY day, round")
        .fetch_all(pool)
        .await?;
    Ok(rows
        .into_iter()
        .filter_map(|row| {
            Round::from_number(row.round).map(|round| ClosedRound {
                day: row.day.to_jiff(),
                round,
            })
        })
        .collect())
}

/// The frozen totals of the candidates of a closed round. The blank votes are
/// never among them.
///
/// # Errors
///
/// Fails if the database is unreachable.
pub async fn round_results(
    pool: &PgPool,
    day: Date,
    round: Round,
) -> Result<Vec<Count>, sqlx::Error> {
    let rows = sqlx::query!(
        "SELECT candidate_id, direct_votes, renewed_votes FROM round_results
         WHERE day = $1 AND round = $2 ORDER BY candidate_id",
        day.to_sqlx(),
        round.number(),
    )
    .fetch_all(pool)
    .await?;
    Ok(rows
        .into_iter()
        .map(|row| Count {
            candidate: CandidateId::new(row.candidate_id),
            direct: row.direct_votes,
            renewed: row.renewed_votes,
        })
        .collect())
}

/// The frozen blank votes of a closed round: none if nobody voted blank.
///
/// # Errors
///
/// Fails if the database is unreachable.
pub async fn round_blanks(pool: &PgPool, day: Date, round: Round) -> Result<Blanks, sqlx::Error> {
    let row = sqlx::query!(
        "SELECT direct_votes, renewed_votes FROM round_blanks WHERE day = $1 AND round = $2",
        day.to_sqlx(),
        round.number(),
    )
    .fetch_optional(pool)
    .await?;
    Ok(row.map_or_else(Blanks::default, |row| Blanks {
        direct: row.direct_votes,
        renewed: row.renewed_votes,
    }))
}

#[cfg(test)]
mod tests {
    use super::{
        ClosedRound, Closing, Closure, close_round, closed_rounds, round_blanks, round_results,
    };
    use crate::{
        candidates::deactivate_candidate,
        duels::duel_on,
        renewals::set_renewal,
        testing::{add_candidate, add_voter, choice, day, id, instant, vote, vote_blank},
    };
    use domain::{
        ballot::Choice,
        round::Round,
        tally::{Blanks, Count, Duel},
    };
    use sqlx::PgPool;

    fn duel(first: &str, second: &str) -> Duel {
        Duel {
            first: id(first),
            second: id(second),
        }
    }

    fn count(candidate: &str, direct: i64, renewed: i64) -> Count {
        Count {
            candidate: id(candidate),
            direct,
            renewed,
        }
    }

    async fn close(pool: &PgPool, round: Round, duel: Option<&Duel>) -> Closure {
        close_round(
            pool,
            &Closing {
                day: day(2),
                round,
                at: instant(2),
                duel,
            },
        )
        .await
        .unwrap()
    }

    async fn results(pool: &PgPool, round: Round) -> Vec<Count> {
        round_results(pool, day(2), round).await.unwrap()
    }

    async fn blanks(pool: &PgPool, round: Round) -> Blanks {
        round_blanks(pool, day(2), round).await.unwrap()
    }

    const fn blank(direct: i64, renewed: i64) -> Blanks {
        Blanks { direct, renewed }
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn closing_freezes_the_totals_of_that_round_only(pool: PgPool) {
        add_candidate(&pool, "a", 1970).await;
        add_candidate(&pool, "b", 1970).await;
        let first = add_voter(&pool, 'a').await;
        let second = add_voter(&pool, 'b').await;
        vote(&pool, &first, 2, Round::First, "a").await;
        vote(&pool, &second, 2, Round::First, "a").await;
        vote(&pool, &first, 3, Round::First, "b").await;

        close(&pool, Round::First, None).await;

        assert_eq!(results(&pool, Round::First).await, [count("a", 2, 0)]);
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn results_are_read_per_round(pool: PgPool) {
        add_candidate(&pool, "a", 1970).await;
        add_candidate(&pool, "b", 1970).await;
        let key = add_voter(&pool, 'a').await;
        vote(&pool, &key, 2, Round::First, "a").await;
        vote(&pool, &key, 2, Round::Second, "b").await;

        close(&pool, Round::First, None).await;
        close(&pool, Round::Second, Some(&duel("a", "b"))).await;

        assert_eq!(results(&pool, Round::Second).await, [count("b", 1, 0)]);
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn closing_twice_changes_nothing(pool: PgPool) {
        add_candidate(&pool, "a", 1970).await;
        add_candidate(&pool, "b", 1970).await;
        let key = add_voter(&pool, 'a').await;
        vote(&pool, &key, 2, Round::First, "a").await;

        assert_eq!(close(&pool, Round::First, None).await, Closure::Closed);
        let late = add_voter(&pool, 'b').await;
        vote(&pool, &late, 2, Round::First, "a").await;

        assert_eq!(
            close(&pool, Round::First, None).await,
            Closure::AlreadyClosed
        );
        assert_eq!(results(&pool, Round::First).await, [count("a", 1, 0)]);
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn a_round_without_votes_can_close(pool: PgPool) {
        assert_eq!(close(&pool, Round::First, None).await, Closure::Closed);
        assert_eq!(results(&pool, Round::First).await, []);
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn the_first_round_fixes_the_duel_with_the_tie_rule(pool: PgPool) {
        add_candidate(&pool, "young", 1980).await;
        add_candidate(&pool, "old", 1950).await;
        add_candidate(&pool, "leader", 1970).await;
        let keys = [
            add_voter(&pool, 'a').await,
            add_voter(&pool, 'b').await,
            add_voter(&pool, 'c').await,
            add_voter(&pool, 'd').await,
        ];
        vote(&pool, &keys[0], 2, Round::First, "leader").await;
        vote(&pool, &keys[1], 2, Round::First, "leader").await;
        vote(&pool, &keys[2], 2, Round::First, "young").await;
        vote(&pool, &keys[3], 2, Round::First, "old").await;

        close(&pool, Round::First, None).await;

        assert_eq!(
            duel_on(&pool, day(2)).await.unwrap(),
            Some(duel("leader", "old"))
        );
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn the_second_round_does_not_fix_a_duel(pool: PgPool) {
        add_candidate(&pool, "a", 1970).await;
        add_candidate(&pool, "b", 1970).await;

        close(&pool, Round::Second, Some(&duel("a", "b"))).await;

        assert_eq!(duel_on(&pool, day(2)).await.unwrap(), None);
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn one_candidate_alone_makes_no_duel(pool: PgPool) {
        add_candidate(&pool, "a", 1970).await;

        close(&pool, Round::First, None).await;

        assert_eq!(duel_on(&pool, day(2)).await.unwrap(), None);
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn a_renewal_votes_at_the_close_when_the_voter_did_not(pool: PgPool) {
        add_candidate(&pool, "a", 1970).await;
        let key = add_voter(&pool, 'a').await;
        set_renewal(&pool, &key, &choice("a"), day(2))
            .await
            .unwrap();

        close(&pool, Round::First, None).await;

        assert_eq!(results(&pool, Round::First).await, [count("a", 0, 1)]);
        let row = sqlx::query!("SELECT voted_at, origin FROM votes")
            .fetch_one(&pool)
            .await
            .unwrap();
        assert_eq!(row.voted_at.to_jiff(), instant(2));
        assert_eq!(row.origin, "renewed");
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn a_direct_vote_wins_over_the_renewal(pool: PgPool) {
        add_candidate(&pool, "a", 1970).await;
        add_candidate(&pool, "b", 1970).await;
        let key = add_voter(&pool, 'a').await;
        set_renewal(&pool, &key, &choice("a"), day(2))
            .await
            .unwrap();
        vote(&pool, &key, 2, Round::First, "b").await;

        close(&pool, Round::First, None).await;

        assert_eq!(results(&pool, Round::First).await, [count("b", 1, 0)]);
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn an_expired_renewal_does_not_vote(pool: PgPool) {
        add_candidate(&pool, "a", 1970).await;
        let key = add_voter(&pool, 'a').await;
        set_renewal(&pool, &key, &choice("a"), day(1))
            .await
            .unwrap();

        close(&pool, Round::First, None).await;

        assert_eq!(results(&pool, Round::First).await, []);
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn a_renewal_for_a_withdrawn_candidate_does_not_vote(pool: PgPool) {
        add_candidate(&pool, "a", 1970).await;
        let key = add_voter(&pool, 'a').await;
        set_renewal(&pool, &key, &choice("a"), day(2))
            .await
            .unwrap();
        deactivate_candidate(&pool, &id("a")).await.unwrap();

        close(&pool, Round::First, None).await;

        assert_eq!(results(&pool, Round::First).await, []);
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn a_renewal_votes_in_the_duel_for_a_finalist(pool: PgPool) {
        add_candidate(&pool, "a", 1970).await;
        add_candidate(&pool, "b", 1970).await;
        let key = add_voter(&pool, 'a').await;
        set_renewal(&pool, &key, &choice("b"), day(2))
            .await
            .unwrap();

        close(&pool, Round::Second, Some(&duel("a", "b"))).await;

        assert_eq!(results(&pool, Round::Second).await, [count("b", 0, 1)]);
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn a_renewal_skips_a_duel_without_its_candidate(pool: PgPool) {
        add_candidate(&pool, "a", 1970).await;
        add_candidate(&pool, "b", 1970).await;
        add_candidate(&pool, "c", 1970).await;
        let key = add_voter(&pool, 'a').await;
        set_renewal(&pool, &key, &choice("c"), day(2))
            .await
            .unwrap();

        close(&pool, Round::Second, Some(&duel("a", "b"))).await;

        assert_eq!(results(&pool, Round::Second).await, []);
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn no_duel_means_no_renewed_vote_in_the_second_round(pool: PgPool) {
        add_candidate(&pool, "a", 1970).await;
        let key = add_voter(&pool, 'a').await;
        set_renewal(&pool, &key, &choice("a"), day(2))
            .await
            .unwrap();

        close(&pool, Round::Second, None).await;

        assert_eq!(results(&pool, Round::Second).await, []);
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn renewed_votes_count_for_the_duel(pool: PgPool) {
        add_candidate(&pool, "a", 1970).await;
        add_candidate(&pool, "b", 1970).await;
        add_candidate(&pool, "c", 1970).await;
        let direct = add_voter(&pool, 'a').await;
        let first = add_voter(&pool, 'b').await;
        let second = add_voter(&pool, 'c').await;
        vote(&pool, &direct, 2, Round::First, "a").await;
        set_renewal(&pool, &first, &choice("b"), day(2))
            .await
            .unwrap();
        set_renewal(&pool, &second, &choice("b"), day(2))
            .await
            .unwrap();

        close(&pool, Round::First, None).await;

        assert_eq!(duel_on(&pool, day(2)).await.unwrap(), Some(duel("b", "a")));
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn closed_rounds_are_listed_oldest_first_even_without_votes(pool: PgPool) {
        for (on, round) in [(3, Round::First), (2, Round::Second), (2, Round::First)] {
            close_round(
                &pool,
                &Closing {
                    day: day(on),
                    round,
                    at: instant(on),
                    duel: None,
                },
            )
            .await
            .unwrap();
        }

        assert_eq!(
            closed_rounds(&pool).await.unwrap(),
            [
                ClosedRound {
                    day: day(2),
                    round: Round::First,
                },
                ClosedRound {
                    day: day(2),
                    round: Round::Second,
                },
                ClosedRound {
                    day: day(3),
                    round: Round::First,
                },
            ]
        );
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn closing_freezes_the_blanks_apart_from_the_candidates(pool: PgPool) {
        add_candidate(&pool, "a", 1970).await;
        let keys = [
            add_voter(&pool, 'a').await,
            add_voter(&pool, 'b').await,
            add_voter(&pool, 'c').await,
        ];
        vote(&pool, &keys[0], 2, Round::First, "a").await;
        vote_blank(&pool, &keys[1], 2, Round::First).await;
        vote_blank(&pool, &keys[2], 2, Round::First).await;
        vote_blank(&pool, &keys[0], 3, Round::First).await;

        close(&pool, Round::First, None).await;

        assert_eq!(results(&pool, Round::First).await, [count("a", 1, 0)]);
        assert_eq!(blanks(&pool, Round::First).await, blank(2, 0));
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn blanks_are_read_per_day_and_round(pool: PgPool) {
        let key = add_voter(&pool, 'a').await;
        vote_blank(&pool, &key, 2, Round::Second).await;

        close(&pool, Round::First, None).await;
        close(&pool, Round::Second, None).await;

        assert_eq!(blanks(&pool, Round::First).await, Blanks::default());
        assert_eq!(blanks(&pool, Round::Second).await, blank(1, 0));
        assert_eq!(
            round_blanks(&pool, day(3), Round::Second).await.unwrap(),
            Blanks::default()
        );
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn a_round_without_blanks_stores_none(pool: PgPool) {
        add_candidate(&pool, "a", 1970).await;
        let key = add_voter(&pool, 'a').await;
        vote(&pool, &key, 2, Round::First, "a").await;

        close(&pool, Round::First, None).await;

        let stored = sqlx::query_scalar!("SELECT count(*) AS \"count!\" FROM round_blanks")
            .fetch_one(&pool)
            .await
            .unwrap();
        assert_eq!(stored, 0);
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn a_blank_majority_never_enters_the_duel(pool: PgPool) {
        add_candidate(&pool, "a", 1970).await;
        add_candidate(&pool, "b", 1970).await;
        add_candidate(&pool, "c", 1970).await;
        let keys = [
            add_voter(&pool, 'a').await,
            add_voter(&pool, 'b').await,
            add_voter(&pool, 'c').await,
            add_voter(&pool, 'd').await,
            add_voter(&pool, 'e').await,
            add_voter(&pool, 'f').await,
        ];
        for key in &keys[..3] {
            vote_blank(&pool, key, 2, Round::First).await;
        }
        vote(&pool, &keys[3], 2, Round::First, "c").await;
        vote(&pool, &keys[4], 2, Round::First, "c").await;
        vote(&pool, &keys[5], 2, Round::First, "a").await;

        close(&pool, Round::First, None).await;

        assert_eq!(duel_on(&pool, day(2)).await.unwrap(), Some(duel("c", "a")));
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn a_blank_renewal_votes_blank_in_the_first_round(pool: PgPool) {
        add_candidate(&pool, "a", 1970).await;
        let key = add_voter(&pool, 'a').await;
        set_renewal(&pool, &key, &Choice::Blank, day(2))
            .await
            .unwrap();

        close(&pool, Round::First, None).await;

        assert_eq!(results(&pool, Round::First).await, []);
        assert_eq!(blanks(&pool, Round::First).await, blank(0, 1));
        let row = sqlx::query!("SELECT candidate_id, origin FROM votes")
            .fetch_one(&pool)
            .await
            .unwrap();
        assert_eq!(row.candidate_id, None);
        assert_eq!(row.origin, "renewed");
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn a_blank_renewal_votes_blank_in_the_duel(pool: PgPool) {
        add_candidate(&pool, "a", 1970).await;
        add_candidate(&pool, "b", 1970).await;
        let renewed = add_voter(&pool, 'a').await;
        let direct = add_voter(&pool, 'b').await;
        set_renewal(&pool, &renewed, &Choice::Blank, day(2))
            .await
            .unwrap();
        vote_blank(&pool, &direct, 2, Round::Second).await;

        close(&pool, Round::Second, Some(&duel("a", "b"))).await;

        assert_eq!(blanks(&pool, Round::Second).await, blank(1, 1));
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn a_blank_renewal_needs_no_duel(pool: PgPool) {
        let key = add_voter(&pool, 'a').await;
        set_renewal(&pool, &key, &Choice::Blank, day(2))
            .await
            .unwrap();

        close(&pool, Round::Second, None).await;

        assert_eq!(blanks(&pool, Round::Second).await, blank(0, 1));
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn an_expired_blank_renewal_does_not_vote(pool: PgPool) {
        let key = add_voter(&pool, 'a').await;
        set_renewal(&pool, &key, &Choice::Blank, day(1))
            .await
            .unwrap();

        close(&pool, Round::First, None).await;

        assert_eq!(blanks(&pool, Round::First).await, Blanks::default());
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn a_direct_vote_wins_over_a_blank_renewal(pool: PgPool) {
        add_candidate(&pool, "a", 1970).await;
        let key = add_voter(&pool, 'a').await;
        set_renewal(&pool, &key, &Choice::Blank, day(2))
            .await
            .unwrap();
        vote(&pool, &key, 2, Round::First, "a").await;

        close(&pool, Round::First, None).await;

        assert_eq!(results(&pool, Round::First).await, [count("a", 1, 0)]);
        assert_eq!(blanks(&pool, Round::First).await, Blanks::default());
    }
}
