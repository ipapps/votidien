//! Global shifts. Direct and renewed votes both count, and no voter is ever
//! exposed one by one. Only votes for a candidate are measured: a blank vote,
//! which has none, leaves its voter out of the measure.

use domain::{
    ids::CandidateId,
    shift::{Flow, Loyalty},
};
use jiff::civil::Date;
use jiff_sqlx::ToSqlx;
use sqlx::PgPool;

/// Compares the first-round votes of `day`, direct or renewed, with each
/// voter's latest direct vote for a candidate before that day.
///
/// # Errors
///
/// Fails if the database is unreachable.
pub async fn daily_flows(pool: &PgPool, day: Date) -> Result<Vec<Flow>, sqlx::Error> {
    let rows = sqlx::query!(
        "SELECT previous.candidate_id AS \"from_id!\",
                current_vote.candidate_id AS \"to_id!\",
                count(*) AS \"voters!\"
         FROM votes current_vote
         CROSS JOIN LATERAL (
             SELECT earlier.candidate_id FROM votes earlier
             WHERE earlier.voter_key = current_vote.voter_key
               AND earlier.round = 1
               AND earlier.origin = 'direct'
               AND earlier.day < $1
               AND earlier.candidate_id IS NOT NULL
             ORDER BY earlier.day DESC
             LIMIT 1
         ) previous
         WHERE current_vote.day = $1
           AND current_vote.round = 1
           AND current_vote.candidate_id IS NOT NULL
         GROUP BY previous.candidate_id, current_vote.candidate_id
         ORDER BY 1, 2",
        day.to_sqlx(),
    )
    .fetch_all(pool)
    .await?;
    Ok(rows
        .into_iter()
        .map(|row| Flow {
            from: CandidateId::new(row.from_id),
            to: CandidateId::new(row.to_id),
            voters: row.voters,
        })
        .collect())
}

/// Where the first-round voters of `day` went in that day's duel, for the
/// voters who chose a candidate in both rounds.
///
/// # Errors
///
/// Fails if the database is unreachable.
pub async fn round_transfers(pool: &PgPool, day: Date) -> Result<Vec<Flow>, sqlx::Error> {
    let rows = sqlx::query!(
        "SELECT first_round.candidate_id AS \"from_id!\",
                second_round.candidate_id AS \"to_id!\",
                count(*) AS \"voters!\"
         FROM votes first_round
         JOIN votes second_round USING (voter_key, day)
         WHERE first_round.day = $1
           AND first_round.round = 1
           AND second_round.round = 2
           AND first_round.candidate_id IS NOT NULL
           AND second_round.candidate_id IS NOT NULL
         GROUP BY first_round.candidate_id, second_round.candidate_id
         ORDER BY 1, 2",
        day.to_sqlx(),
    )
    .fetch_all(pool)
    .await?;
    Ok(rows
        .into_iter()
        .map(|row| Flow {
            from: CandidateId::new(row.from_id),
            to: CandidateId::new(row.to_id),
            voters: row.voters,
        })
        .collect())
}

/// For each candidate, how many of their current voters never chose anyone
/// else. A voter belongs to the candidate of their latest vote, and nobody's
/// while that vote is blank. A blank vote is never another choice.
///
/// # Errors
///
/// Fails if the database is unreachable.
pub async fn loyalty(pool: &PgPool, day: Date) -> Result<Vec<Loyalty>, sqlx::Error> {
    let rows = sqlx::query!(
        "SELECT latest AS \"candidate_id!\",
                count(*) FILTER (WHERE choices = 1) AS \"loyal!\",
                count(*) AS \"voters!\"
         FROM (
             SELECT (array_agg(candidate_id ORDER BY day DESC))[1] AS latest,
                    count(DISTINCT candidate_id) AS choices
             FROM votes
             WHERE round = 1 AND day <= $1
             GROUP BY voter_key
         ) per_voter
         WHERE latest IS NOT NULL
         GROUP BY latest
         ORDER BY 1",
        day.to_sqlx(),
    )
    .fetch_all(pool)
    .await?;
    Ok(rows
        .into_iter()
        .map(|row| Loyalty {
            candidate: CandidateId::new(row.candidate_id),
            loyal: row.loyal,
            voters: row.voters,
        })
        .collect())
}

#[cfg(test)]
mod tests {
    use super::{daily_flows, loyalty, round_transfers};
    use crate::{
        closing::{Closing, close_round},
        renewals::set_renewal,
        testing::{add_candidate, add_voter, choice, day, id, instant, vote, vote_blank},
    };
    use domain::{
        round::Round,
        shift::{Flow, Loyalty},
    };
    use jiff_sqlx::ToSqlx;
    use sqlx::PgPool;

    fn flow(from: &str, to: &str, voters: i64) -> Flow {
        Flow {
            from: id(from),
            to: id(to),
            voters,
        }
    }

    async fn candidates(pool: &PgPool) {
        add_candidate(pool, "a", 1970).await;
        add_candidate(pool, "b", 1970).await;
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn daily_flows_compare_with_the_day_before(pool: PgPool) {
        candidates(&pool).await;
        let stays = add_voter(&pool, 'a').await;
        let moves = add_voter(&pool, 'b').await;
        vote(&pool, &stays, 2, Round::First, "a").await;
        vote(&pool, &moves, 2, Round::First, "a").await;
        vote(&pool, &stays, 3, Round::First, "a").await;
        vote(&pool, &moves, 3, Round::First, "b").await;

        let flows = daily_flows(&pool, day(3)).await.unwrap();

        assert_eq!(flows, [flow("a", "a", 1), flow("a", "b", 1)]);
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn a_day_without_a_previous_vote_makes_no_flow(pool: PgPool) {
        candidates(&pool).await;
        let key = add_voter(&pool, 'a').await;
        vote(&pool, &key, 3, Round::First, "a").await;

        assert_eq!(daily_flows(&pool, day(3)).await.unwrap(), []);
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn a_flow_starts_from_the_latest_direct_vote(pool: PgPool) {
        candidates(&pool).await;
        let key = add_voter(&pool, 'a').await;
        vote(&pool, &key, 2, Round::First, "a").await;
        vote(&pool, &key, 3, Round::First, "b").await;
        vote(&pool, &key, 5, Round::First, "a").await;

        let flows = daily_flows(&pool, day(5)).await.unwrap();

        assert_eq!(flows, [flow("b", "a", 1)]);
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn a_renewed_vote_counts_as_the_vote_of_the_day(pool: PgPool) {
        candidates(&pool).await;
        let key = add_voter(&pool, 'a').await;
        vote(&pool, &key, 2, Round::First, "a").await;
        set_renewal(&pool, &key, &choice("b"), day(3))
            .await
            .unwrap();
        close_round(
            &pool,
            &Closing {
                day: day(3),
                round: Round::First,
                at: instant(3),
                duel: None,
            },
        )
        .await
        .unwrap();

        assert_eq!(
            daily_flows(&pool, day(3)).await.unwrap(),
            [flow("a", "b", 1)]
        );
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn the_comparison_reads_the_last_direct_vote(pool: PgPool) {
        candidates(&pool).await;
        let key = add_voter(&pool, 'a').await;
        vote(&pool, &key, 2, Round::First, "a").await;
        set_renewal(&pool, &key, &choice("b"), day(3))
            .await
            .unwrap();
        close_round(
            &pool,
            &Closing {
                day: day(3),
                round: Round::First,
                at: instant(3),
                duel: None,
            },
        )
        .await
        .unwrap();
        vote(&pool, &key, 4, Round::First, "b").await;

        assert_eq!(
            daily_flows(&pool, day(4)).await.unwrap(),
            [flow("a", "b", 1)]
        );
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn transfers_follow_voters_from_the_first_round_to_the_duel(pool: PgPool) {
        add_candidate(&pool, "a", 1970).await;
        add_candidate(&pool, "b", 1970).await;
        add_candidate(&pool, "out", 1970).await;
        let key = add_voter(&pool, 'a').await;
        let other = add_voter(&pool, 'b').await;
        vote(&pool, &key, 2, Round::First, "out").await;
        vote(&pool, &key, 2, Round::Second, "a").await;
        vote(&pool, &other, 3, Round::First, "out").await;
        vote(&pool, &other, 3, Round::Second, "b").await;

        let flows = round_transfers(&pool, day(2)).await.unwrap();

        assert_eq!(flows, [flow("out", "a", 1)]);
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn transfers_count_renewed_votes(pool: PgPool) {
        candidates(&pool).await;
        let key = add_voter(&pool, 'a').await;
        let other = add_voter(&pool, 'b').await;
        vote(&pool, &key, 2, Round::First, "a").await;
        vote(&pool, &other, 2, Round::Second, "b").await;
        for (voter, round) in [(&key, 2_i16), (&other, 1_i16)] {
            sqlx::query!(
                "INSERT INTO votes (voter_key, day, round, candidate_id, voted_at, origin)
                 VALUES ($1, $2, $3, 'a', $4, 'renewed')",
                voter.as_str(),
                day(2).to_sqlx(),
                round,
                instant(2).to_sqlx(),
            )
            .execute(&pool)
            .await
            .unwrap();
        }

        assert_eq!(
            round_transfers(&pool, day(2)).await.unwrap(),
            [flow("a", "a", 1), flow("a", "b", 1)]
        );
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn loyalty_counts_renewed_votes_but_not_the_second_round(pool: PgPool) {
        candidates(&pool).await;
        let loyal = add_voter(&pool, 'a').await;
        let moved = add_voter(&pool, 'b').await;
        vote(&pool, &loyal, 2, Round::First, "a").await;
        vote(&pool, &loyal, 2, Round::Second, "b").await;
        vote(&pool, &moved, 2, Round::First, "a").await;
        for (voter, candidate) in [(&loyal, "a"), (&moved, "b")] {
            sqlx::query!(
                "INSERT INTO votes (voter_key, day, round, candidate_id, voted_at, origin)
                 VALUES ($1, $2, 1, $3, $4, 'renewed')",
                voter.as_str(),
                day(3).to_sqlx(),
                candidate,
                instant(3).to_sqlx(),
            )
            .execute(&pool)
            .await
            .unwrap();
        }

        let result = loyalty(&pool, day(3)).await.unwrap();

        assert_eq!(
            result,
            [
                Loyalty {
                    candidate: id("a"),
                    loyal: 1,
                    voters: 1,
                },
                Loyalty {
                    candidate: id("b"),
                    loyal: 0,
                    voters: 1,
                },
            ]
        );
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn a_voter_who_turns_blank_leaves_the_daily_flows(pool: PgPool) {
        candidates(&pool).await;
        let blank = add_voter(&pool, 'a').await;
        let moves = add_voter(&pool, 'b').await;
        vote(&pool, &blank, 2, Round::First, "a").await;
        vote(&pool, &moves, 2, Round::First, "a").await;
        vote_blank(&pool, &blank, 3, Round::First).await;
        vote(&pool, &moves, 3, Round::First, "b").await;

        assert_eq!(
            daily_flows(&pool, day(3)).await.unwrap(),
            [flow("a", "b", 1)]
        );
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn a_flow_after_a_blank_starts_from_the_last_candidate(pool: PgPool) {
        candidates(&pool).await;
        let key = add_voter(&pool, 'a').await;
        vote(&pool, &key, 2, Round::First, "a").await;
        vote_blank(&pool, &key, 3, Round::First).await;
        vote(&pool, &key, 4, Round::First, "b").await;

        assert_eq!(
            daily_flows(&pool, day(4)).await.unwrap(),
            [flow("a", "b", 1)]
        );
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn only_blank_votes_make_no_flow(pool: PgPool) {
        let key = add_voter(&pool, 'a').await;
        vote_blank(&pool, &key, 2, Round::First).await;
        vote_blank(&pool, &key, 3, Round::First).await;

        assert_eq!(daily_flows(&pool, day(3)).await.unwrap(), []);
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn a_blank_vote_in_either_round_leaves_the_transfers(pool: PgPool) {
        candidates(&pool).await;
        let blank_first = add_voter(&pool, 'a').await;
        let blank_second = add_voter(&pool, 'b').await;
        let counted = add_voter(&pool, 'c').await;
        vote_blank(&pool, &blank_first, 2, Round::First).await;
        vote(&pool, &blank_first, 2, Round::Second, "a").await;
        vote(&pool, &blank_second, 2, Round::First, "a").await;
        vote_blank(&pool, &blank_second, 2, Round::Second).await;
        vote(&pool, &counted, 2, Round::First, "b").await;
        vote(&pool, &counted, 2, Round::Second, "a").await;

        assert_eq!(
            round_transfers(&pool, day(2)).await.unwrap(),
            [flow("b", "a", 1)]
        );
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn a_voter_whose_latest_vote_is_blank_leaves_the_loyalty(pool: PgPool) {
        candidates(&pool).await;
        let blank = add_voter(&pool, 'a').await;
        let loyal = add_voter(&pool, 'b').await;
        vote(&pool, &blank, 2, Round::First, "a").await;
        vote(&pool, &loyal, 2, Round::First, "a").await;
        vote_blank(&pool, &blank, 3, Round::First).await;

        assert_eq!(
            loyalty(&pool, day(3)).await.unwrap(),
            [Loyalty {
                candidate: id("a"),
                loyal: 1,
                voters: 1,
            }]
        );
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn a_blank_vote_is_not_another_choice_for_the_loyalty(pool: PgPool) {
        candidates(&pool).await;
        let key = add_voter(&pool, 'a').await;
        vote(&pool, &key, 2, Round::First, "a").await;
        vote_blank(&pool, &key, 3, Round::First).await;
        vote(&pool, &key, 4, Round::First, "a").await;

        assert_eq!(
            loyalty(&pool, day(4)).await.unwrap(),
            [Loyalty {
                candidate: id("a"),
                loyal: 1,
                voters: 1,
            }]
        );
    }
}
