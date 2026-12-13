use crate::renewals::on_ballot;
use domain::{
    ballot::Choice,
    ids::{CandidateId, VoterKey},
    round::Round,
    tally::Duel,
};
use jiff::{Timestamp, civil::Date};
use jiff_sqlx::ToSqlx;
use sqlx::{PgExecutor, PgPool};

/// Registers a voter on their first login. Later logins change nothing.
///
/// # Errors
///
/// Fails if the database is unreachable.
pub async fn ensure_voter(
    pool: &PgPool,
    voter: &VoterKey,
    first_seen: Date,
) -> Result<(), sqlx::Error> {
    sqlx::query!(
        "INSERT INTO voters (voter_key, first_seen) VALUES ($1, $2)
         ON CONFLICT (voter_key) DO NOTHING",
        voter.as_str(),
        first_seen.to_sqlx(),
    )
    .execute(pool)
    .await
    .map(|_| ())
}

/// Erases a voter, their votes and their renewal.
///
/// # Errors
///
/// Fails if the database is unreachable.
pub async fn delete_voter(pool: &PgPool, voter: &VoterKey) -> Result<(), sqlx::Error> {
    sqlx::query!("DELETE FROM voters WHERE voter_key = $1", voter.as_str())
        .execute(pool)
        .await
        .map(|_| ())
}

/// A vote cast by the voter themselves.
#[derive(Debug, Clone, Copy)]
pub struct NewVote<'a> {
    pub voter: &'a VoterKey,
    pub day: Date,
    pub round: Round,
    pub choice: &'a Choice,
    pub at: Timestamp,
}

/// What happened to a vote.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Recorded {
    Accepted,
    AlreadyVoted,
}

/// Stores a direct vote, without a candidate when it is blank. The primary key
/// forbids a second vote, even under simultaneous requests.
///
/// # Errors
///
/// Fails if the database is unreachable.
pub async fn record_vote(
    database: impl PgExecutor<'_>,
    vote: &NewVote<'_>,
) -> Result<Recorded, sqlx::Error> {
    let result = sqlx::query!(
        "INSERT INTO votes (voter_key, day, round, candidate_id, voted_at, origin)
         VALUES ($1, $2, $3, $4, $5, 'direct')
         ON CONFLICT (voter_key, day, round) DO NOTHING",
        vote.voter.as_str(),
        vote.day.to_sqlx(),
        vote.round.number(),
        vote.choice.candidate().map(CandidateId::as_str),
        vote.at.to_sqlx(),
    )
    .execute(database)
    .await?;
    Ok(if result.rows_affected() == 1 {
        Recorded::Accepted
    } else {
        Recorded::AlreadyVoted
    })
}

/// The voters of a round so far, for the live participation, blank votes
/// included. A running renewal counts from the opening, once for its owner,
/// so the number stays the same when the close casts it.
///
/// # Errors
///
/// Fails if the database is unreachable.
pub async fn participation(
    pool: &PgPool,
    day: Date,
    round: Round,
    duel: Option<&Duel>,
) -> Result<i64, sqlx::Error> {
    let standing = on_ballot(round, duel);
    sqlx::query_scalar!(
        "SELECT count(*) AS \"count!\" FROM (
             SELECT voter_key FROM votes WHERE day = $1 AND round = $2
             UNION
             SELECT voter_key FROM due_renewals($1, $3)
         ) AS voters",
        day.to_sqlx(),
        round.number(),
        standing.as_deref(),
    )
    .fetch_one(pool)
    .await
}

/// The rounds this voter already voted in today, without saying for whom.
///
/// # Errors
///
/// Fails if the database is unreachable.
pub async fn has_voted(
    pool: &PgPool,
    voter: &VoterKey,
    day: Date,
    round: Round,
) -> Result<bool, sqlx::Error> {
    sqlx::query_scalar!(
        "SELECT EXISTS (
             SELECT 1 FROM votes WHERE voter_key = $1 AND day = $2 AND round = $3
         ) AS \"voted!\"",
        voter.as_str(),
        day.to_sqlx(),
        round.number(),
    )
    .fetch_one(pool)
    .await
}

#[cfg(test)]
mod tests {
    use super::{
        NewVote, Recorded, delete_voter, ensure_voter, has_voted, participation, record_vote,
    };
    use crate::{
        candidates::deactivate_candidate,
        closing::{Closing, close_round},
        renewals::set_renewal,
        testing::{add_candidate, add_voter, choice, day, id, instant, vote, vote_blank, voter},
    };
    use domain::{ballot::Choice, ids::VoterKey, round::Round, tally::Duel};
    use sqlx::PgPool;

    /// The voters of the second day.
    async fn voters(pool: &PgPool, round: Round, duel: Option<&Duel>) -> i64 {
        participation(pool, day(2), round, duel).await.unwrap()
    }

    async fn renew(pool: &PgPool, key: &VoterKey, choice: &Choice, until: i8) {
        set_renewal(pool, key, choice, day(until)).await.unwrap();
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn registering_a_voter_twice_keeps_the_first_date(pool: PgPool) {
        let key = voter('a');

        ensure_voter(&pool, &key, day(1)).await.unwrap();
        ensure_voter(&pool, &key, day(2)).await.unwrap();

        let first_seen = sqlx::query_scalar!("SELECT first_seen FROM voters")
            .fetch_one(&pool)
            .await
            .unwrap();
        assert_eq!(first_seen.to_jiff(), day(1));
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn a_first_vote_is_accepted_and_a_second_is_refused(pool: PgPool) {
        add_candidate(&pool, "a", 1970).await;
        add_candidate(&pool, "b", 1970).await;
        let key = add_voter(&pool, 'a').await;
        let first = NewVote {
            voter: &key,
            day: day(2),
            round: Round::First,
            choice: &choice("a"),
            at: instant(2),
        };
        let second = NewVote {
            choice: &choice("b"),
            ..first
        };

        assert_eq!(
            record_vote(&pool, &first).await.unwrap(),
            Recorded::Accepted
        );
        assert_eq!(
            record_vote(&pool, &second).await.unwrap(),
            Recorded::AlreadyVoted
        );

        let stored = sqlx::query_scalar!("SELECT candidate_id FROM votes")
            .fetch_all(&pool)
            .await
            .unwrap();
        assert_eq!(stored, [Some("a".to_owned())]);
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn a_blank_vote_is_stored_without_a_candidate(pool: PgPool) {
        let key = add_voter(&pool, 'a').await;

        vote_blank(&pool, &key, 2, Round::First).await;

        let row = sqlx::query!("SELECT candidate_id, origin FROM votes")
            .fetch_one(&pool)
            .await
            .unwrap();
        assert_eq!(row.candidate_id, None);
        assert_eq!(row.origin, "direct");
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn a_blank_vote_is_the_one_vote_of_its_round(pool: PgPool) {
        add_candidate(&pool, "a", 1970).await;
        let key = add_voter(&pool, 'a').await;
        let blank = NewVote {
            voter: &key,
            day: day(2),
            round: Round::Second,
            choice: &Choice::Blank,
            at: instant(2),
        };

        assert_eq!(
            record_vote(&pool, &blank).await.unwrap(),
            Recorded::Accepted
        );
        assert_eq!(
            record_vote(
                &pool,
                &NewVote {
                    choice: &choice("a"),
                    ..blank
                }
            )
            .await
            .unwrap(),
            Recorded::AlreadyVoted
        );
        assert_eq!(
            record_vote(&pool, &blank).await.unwrap(),
            Recorded::AlreadyVoted
        );
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn a_vote_keeps_its_exact_time_and_direct_origin(pool: PgPool) {
        add_candidate(&pool, "a", 1970).await;
        let key = add_voter(&pool, 'a').await;

        vote(&pool, &key, 2, Round::First, "a").await;

        let row = sqlx::query!("SELECT voted_at, origin FROM votes")
            .fetch_one(&pool)
            .await
            .unwrap();
        assert_eq!(row.voted_at.to_jiff(), instant(2));
        assert_eq!(row.origin, "direct");
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn the_same_voter_can_vote_in_each_round_and_each_day(pool: PgPool) {
        add_candidate(&pool, "a", 1970).await;
        let key = add_voter(&pool, 'a').await;

        vote(&pool, &key, 2, Round::First, "a").await;
        vote(&pool, &key, 2, Round::Second, "a").await;
        vote(&pool, &key, 3, Round::First, "a").await;

        let count = sqlx::query_scalar!("SELECT count(*) AS \"count!\" FROM votes")
            .fetch_one(&pool)
            .await
            .unwrap();
        assert_eq!(count, 3);
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn participation_counts_one_round_of_one_day(pool: PgPool) {
        add_candidate(&pool, "a", 1970).await;
        let first = add_voter(&pool, 'a').await;
        let second = add_voter(&pool, 'b').await;
        vote(&pool, &first, 2, Round::First, "a").await;
        vote(&pool, &second, 2, Round::First, "a").await;
        vote(&pool, &first, 2, Round::Second, "a").await;
        vote(&pool, &first, 3, Round::First, "a").await;

        let count = participation(&pool, day(2), Round::First, None)
            .await
            .unwrap();

        assert_eq!(count, 2);
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn participation_counts_blank_votes(pool: PgPool) {
        add_candidate(&pool, "a", 1970).await;
        let first = add_voter(&pool, 'a').await;
        let second = add_voter(&pool, 'b').await;
        vote(&pool, &first, 2, Round::First, "a").await;
        vote_blank(&pool, &second, 2, Round::First).await;

        let count = participation(&pool, day(2), Round::First, None)
            .await
            .unwrap();

        assert_eq!(count, 2);
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn participation_counts_a_renewal_before_its_owner_votes(pool: PgPool) {
        add_candidate(&pool, "a", 1970).await;
        add_candidate(&pool, "b", 1970).await;
        let voter = add_voter(&pool, 'a').await;
        let renewer = add_voter(&pool, 'b').await;
        vote(&pool, &voter, 2, Round::First, "a").await;
        renew(&pool, &renewer, &choice("a"), 2).await;

        assert_eq!(voters(&pool, Round::First, None).await, 2);

        vote(&pool, &renewer, 2, Round::First, "b").await;

        assert_eq!(voters(&pool, Round::First, None).await, 2);
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn participation_leaves_out_a_renewal_that_would_not_vote(pool: PgPool) {
        add_candidate(&pool, "a", 1970).await;
        add_candidate(&pool, "b", 1970).await;
        let expired = add_voter(&pool, 'a').await;
        let withdrawn = add_voter(&pool, 'b').await;
        renew(&pool, &expired, &choice("a"), 1).await;
        renew(&pool, &withdrawn, &choice("b"), 5).await;
        deactivate_candidate(&pool, &id("b")).await.unwrap();

        assert_eq!(voters(&pool, Round::First, None).await, 0);
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn participation_of_a_duel_only_counts_its_renewals_and_the_blank_ones(pool: PgPool) {
        for candidate in ["a", "b", "c"] {
            add_candidate(&pool, candidate, 1970).await;
        }
        for (digit, candidate) in [('a', "a"), ('b', "b"), ('c', "c")] {
            let key = add_voter(&pool, digit).await;
            renew(&pool, &key, &choice(candidate), 5).await;
        }
        let blank = add_voter(&pool, 'd').await;
        renew(&pool, &blank, &Choice::Blank, 5).await;
        let duel = Duel {
            first: id("a"),
            second: id("b"),
        };

        assert_eq!(voters(&pool, Round::First, None).await, 4);
        assert_eq!(voters(&pool, Round::Second, Some(&duel)).await, 3);
        assert_eq!(voters(&pool, Round::Second, None).await, 1);
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn the_close_does_not_move_the_participation(pool: PgPool) {
        add_candidate(&pool, "a", 1970).await;
        let voter = add_voter(&pool, 'a').await;
        let renewer = add_voter(&pool, 'b').await;
        vote(&pool, &voter, 2, Round::First, "a").await;
        renew(&pool, &renewer, &choice("a"), 5).await;
        let before = voters(&pool, Round::First, None).await;

        close_round(
            &pool,
            &Closing {
                day: day(2),
                round: Round::First,
                at: instant(2),
                duel: None,
            },
        )
        .await
        .unwrap();

        assert_eq!(before, 2);
        assert_eq!(voters(&pool, Round::First, None).await, before);
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn has_voted_looks_at_one_voter_one_day_and_one_round(pool: PgPool) {
        add_candidate(&pool, "a", 1970).await;
        let key = add_voter(&pool, 'a').await;
        let other = add_voter(&pool, 'b').await;
        vote(&pool, &key, 2, Round::First, "a").await;

        assert!(has_voted(&pool, &key, day(2), Round::First).await.unwrap());
        assert!(!has_voted(&pool, &key, day(2), Round::Second).await.unwrap());
        assert!(!has_voted(&pool, &key, day(3), Round::First).await.unwrap());
        assert!(
            !has_voted(&pool, &other, day(2), Round::First)
                .await
                .unwrap()
        );
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn deleting_a_voter_erases_their_votes_only(pool: PgPool) {
        add_candidate(&pool, "a", 1970).await;
        let key = add_voter(&pool, 'a').await;
        let other = add_voter(&pool, 'b').await;
        vote(&pool, &key, 2, Round::First, "a").await;
        vote(&pool, &other, 2, Round::First, "a").await;

        delete_voter(&pool, &key).await.unwrap();

        let voters = sqlx::query_scalar!("SELECT count(*) AS \"count!\" FROM voters")
            .fetch_one(&pool)
            .await
            .unwrap();
        let votes = sqlx::query_scalar!("SELECT count(*) AS \"count!\" FROM votes")
            .fetch_one(&pool)
            .await
            .unwrap();
        assert_eq!((voters, votes), (1, 1));
    }
}
