use data::{
    candidates::active_contenders,
    duels::{duel_on, finalists},
    renewals::{clear_renewal, drop_finished_renewal, set_renewal, start_renewal},
    votes::{NewVote, Recorded, record_vote},
};
use domain::{
    ballot::{Choice, Refusal, check},
    calendar::Calendar,
    ids::{CandidateId, VoterKey},
    renewal::renewal_ends_on,
    round::Round,
    tally::Duel,
};
use jiff::{Timestamp, civil::Date};
use sqlx::{PgConnection, PgPool};

/// What a vote does to the renewal of its voter.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Renewing {
    /// The box is ticked: seven days start again.
    Start,
    /// The box is there and unticked: a running renewal stops.
    Stop,
    /// No box, on the website or at the duel of the app: a running renewal
    /// goes on untouched.
    Untouched,
}

/// A vote for a candidate or blank, from the app or the website.
#[derive(Debug, Clone)]
pub struct VoteRequest {
    pub voter: VoterKey,
    pub round: Round,
    pub choice: Choice,
    pub renewing: Renewing,
}

#[derive(Debug, thiserror::Error)]
pub enum VoteError {
    #[error("vote refused: {0:?}")]
    Refused(Refusal),
    #[error(transparent)]
    Database(#[from] sqlx::Error),
}

/// Applies the rules, stores the vote and updates the renewal, both or
/// neither: a vote that stops a renewal never leaves it running.
///
/// # Errors
///
/// Returns the refusal when the rules forbid this vote, or the storage error.
pub async fn cast_vote(
    pool: &PgPool,
    calendar: &Calendar,
    now: Timestamp,
    paused: bool,
    request: &VoteRequest,
) -> Result<Recorded, VoteError> {
    let phase = calendar.phase_at(now, paused);
    let duel = duel_of(pool, calendar, phase.day, request.round).await?;
    let active: Vec<CandidateId> = active_contenders(pool)
        .await?
        .into_iter()
        .map(|contender| contender.id)
        .collect();
    check(
        &phase,
        request.round,
        &request.choice,
        &active,
        duel.as_ref(),
    )
    .map_err(VoteError::Refused)?;

    let mut transaction = pool.begin().await?;
    let recorded = record_vote(
        &mut *transaction,
        &NewVote {
            voter: &request.voter,
            day: phase.day,
            round: request.round,
            choice: &request.choice,
            at: now,
        },
    )
    .await?;

    if recorded == Recorded::Accepted {
        follow_renewal(&mut transaction, request, phase.day).await?;
    }
    transaction.commit().await?;
    Ok(recorded)
}

/// An unticked vote stops the renewal, and a ticked one restarts the seven
/// days. A first-round vote also changes the choice, blank or not, and a duel
/// vote never changes a renewal still running.
async fn follow_renewal(
    database: &mut PgConnection,
    request: &VoteRequest,
    day: Date,
) -> Result<(), sqlx::Error> {
    let (voter, choice) = (&request.voter, &request.choice);
    let ends_on = renewal_ends_on(day);
    match (request.renewing, request.round) {
        (Renewing::Untouched, _) => Ok(()),
        (Renewing::Stop, _) => clear_renewal(database, voter).await,
        (Renewing::Start, Round::First) => set_renewal(database, voter, choice, ends_on).await,
        (Renewing::Start, Round::Second) => {
            drop_finished_renewal(&mut *database, voter, day).await?;
            start_renewal(database, voter, choice, ends_on).await
        }
    }
}

/// The duel of a day: the real finalists between the real rounds, otherwise
/// the two leaders of that day's first round.
pub(crate) async fn duel_of(
    pool: &PgPool,
    calendar: &Calendar,
    day: Date,
    round: Round,
) -> Result<Option<Duel>, sqlx::Error> {
    if round == Round::First {
        Ok(None)
    } else if calendar.is_between_rounds(day) {
        finalists(pool).await
    } else {
        duel_on(pool, day).await
    }
}

#[cfg(test)]
mod tests {
    use super::{Renewing, VoteError, VoteRequest, cast_vote};
    use crate::testing::{
        add_candidate, add_voter, calendar, choice, date, id, paris, renewal_of, votes_in,
    };
    use data::{
        candidates::deactivate_candidate,
        closing::{Closing, close_round},
        duels::set_finalists,
        renewals::set_renewal,
        votes::Recorded,
    };
    use domain::{
        ballot::{Choice, Refusal},
        ids::VoterKey,
        round::Round,
        tally::Duel,
    };
    use jiff::Timestamp;
    use sqlx::PgPool;

    const IN_FIRST_ROUND: (i8, i8, i8) = (1, 12, 10);
    const IN_SECOND_ROUND: (i8, i8, i8) = (1, 12, 19);
    const BETWEEN_ROUNDS: (i8, i8, i8) = (4, 20, 10);

    fn at((month, day, hour): (i8, i8, i8)) -> Timestamp {
        paris(month, day, hour)
    }

    const fn ticked(renew: bool) -> Renewing {
        if renew {
            Renewing::Start
        } else {
            Renewing::Stop
        }
    }

    fn request(voter: &VoterKey, round: Round, candidate: &str, renew: bool) -> VoteRequest {
        VoteRequest {
            voter: voter.clone(),
            round,
            choice: choice(candidate),
            renewing: ticked(renew),
        }
    }

    fn blank(voter: &VoterKey, round: Round, renew: bool) -> VoteRequest {
        VoteRequest {
            voter: voter.clone(),
            round,
            choice: Choice::Blank,
            renewing: ticked(renew),
        }
    }

    async fn vote(
        pool: &PgPool,
        now: Timestamp,
        request: &VoteRequest,
    ) -> Result<Recorded, VoteError> {
        cast_vote(pool, &calendar(), now, false, request).await
    }

    fn is_refused(result: &Result<Recorded, VoteError>, expected: Refusal) -> bool {
        matches!(result, Err(VoteError::Refused(refusal)) if *refusal == expected)
    }

    /// Closes the first round of January 12 with `a` and `b` in the duel.
    async fn fix_duel(pool: &PgPool) {
        let first = add_voter(pool, 'e').await;
        let second = add_voter(pool, 'f').await;
        vote(
            pool,
            at(IN_FIRST_ROUND),
            &request(&first, Round::First, "a", false),
        )
        .await
        .unwrap();
        vote(
            pool,
            at(IN_FIRST_ROUND),
            &request(&second, Round::First, "b", false),
        )
        .await
        .unwrap();
        close_round(
            pool,
            &Closing {
                day: date(1, 12),
                round: Round::First,
                at: paris(1, 12, 18),
                duel: None,
            },
        )
        .await
        .unwrap();
    }

    async fn setup(pool: &PgPool) -> VoterKey {
        add_candidate(pool, "a").await;
        add_candidate(pool, "b").await;
        add_candidate(pool, "c").await;
        add_voter(pool, 'a').await
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_valid_vote_is_stored(pool: PgPool) {
        let key = setup(&pool).await;

        let result = vote(
            &pool,
            at(IN_FIRST_ROUND),
            &request(&key, Round::First, "a", false),
        )
        .await;

        assert_eq!(result.unwrap(), Recorded::Accepted);
        assert_eq!(votes_in(&pool).await, 1);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_vote_is_stored_on_the_paris_day_at_the_exact_time(pool: PgPool) {
        let key = setup(&pool).await;
        let now = at(IN_FIRST_ROUND);

        vote(&pool, now, &request(&key, Round::First, "a", false))
            .await
            .unwrap();

        let row = sqlx::query!("SELECT day, voted_at FROM votes")
            .fetch_one(&pool)
            .await
            .unwrap();
        assert_eq!(row.day.to_jiff(), date(1, 12));
        assert_eq!(row.voted_at.to_jiff(), now);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn voting_twice_is_refused_by_the_database(pool: PgPool) {
        let key = setup(&pool).await;
        let ballot = request(&key, Round::First, "a", false);

        vote(&pool, at(IN_FIRST_ROUND), &ballot).await.unwrap();
        let again = vote(&pool, at(IN_FIRST_ROUND), &ballot).await;

        assert_eq!(again.unwrap(), Recorded::AlreadyVoted);
        assert_eq!(votes_in(&pool).await, 1);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_closed_round_stores_nothing(pool: PgPool) {
        let key = setup(&pool).await;

        let result = vote(
            &pool,
            paris(1, 12, 7),
            &request(&key, Round::First, "a", false),
        )
        .await;

        assert!(is_refused(&result, Refusal::RoundClosed));
        assert_eq!(votes_in(&pool).await, 0);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_pause_refuses_every_vote(pool: PgPool) {
        let key = setup(&pool).await;
        let ballot = request(&key, Round::First, "a", false);

        let result = cast_vote(&pool, &calendar(), at(IN_FIRST_ROUND), true, &ballot).await;

        assert!(is_refused(&result, Refusal::RoundClosed));
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_silent_day_refuses_every_vote(pool: PgPool) {
        let key = setup(&pool).await;

        let result = vote(
            &pool,
            paris(4, 17, 10),
            &request(&key, Round::First, "a", false),
        )
        .await;

        assert!(is_refused(&result, Refusal::RoundClosed));
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_withdrawn_candidate_is_refused(pool: PgPool) {
        let key = setup(&pool).await;
        deactivate_candidate(&pool, &id("a")).await.unwrap();

        let result = vote(
            &pool,
            at(IN_FIRST_ROUND),
            &request(&key, Round::First, "a", false),
        )
        .await;

        assert!(is_refused(&result, Refusal::UnknownCandidate));
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn the_second_round_only_accepts_the_duel_of_the_day(pool: PgPool) {
        let key = setup(&pool).await;
        fix_duel(&pool).await;

        let outside = vote(
            &pool,
            at(IN_SECOND_ROUND),
            &request(&key, Round::Second, "c", false),
        )
        .await;
        let inside = vote(
            &pool,
            at(IN_SECOND_ROUND),
            &request(&key, Round::Second, "a", false),
        )
        .await;

        assert!(is_refused(&outside, Refusal::NotInDuel));
        assert_eq!(inside.unwrap(), Recorded::Accepted);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn between_the_real_rounds_the_duel_is_the_finalists(pool: PgPool) {
        let key = setup(&pool).await;
        set_finalists(
            &pool,
            &Duel {
                first: id("b"),
                second: id("c"),
            },
        )
        .await
        .unwrap();

        let outside = vote(
            &pool,
            at(BETWEEN_ROUNDS),
            &request(&key, Round::Second, "a", false),
        )
        .await;
        let inside = vote(
            &pool,
            at(BETWEEN_ROUNDS),
            &request(&key, Round::Second, "b", false),
        )
        .await;

        assert!(is_refused(&outside, Refusal::NotInDuel));
        assert_eq!(inside.unwrap(), Recorded::Accepted);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn asking_to_renew_lasts_seven_days(pool: PgPool) {
        let key = setup(&pool).await;

        vote(
            &pool,
            at(IN_FIRST_ROUND),
            &request(&key, Round::First, "a", true),
        )
        .await
        .unwrap();

        assert_eq!(
            renewal_of(&pool, &key).await,
            Some((choice("a"), date(1, 19)))
        );
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn not_asking_to_renew_creates_nothing(pool: PgPool) {
        let key = setup(&pool).await;

        vote(
            &pool,
            at(IN_FIRST_ROUND),
            &request(&key, Round::First, "a", false),
        )
        .await
        .unwrap();

        assert_eq!(renewal_of(&pool, &key).await, None);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_ticked_first_round_vote_moves_the_renewal_and_restarts_it(pool: PgPool) {
        let key = setup(&pool).await;
        set_renewal(&pool, &key, &choice("a"), date(1, 15))
            .await
            .unwrap();

        vote(
            &pool,
            at(IN_FIRST_ROUND),
            &request(&key, Round::First, "b", true),
        )
        .await
        .unwrap();

        assert_eq!(
            renewal_of(&pool, &key).await,
            Some((choice("b"), date(1, 19)))
        );
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_vote_whose_renewal_cannot_stop_is_not_recorded(pool: PgPool) {
        let key = setup(&pool).await;
        sqlx::raw_sql("ALTER TABLE renewals RENAME TO unreachable")
            .execute(&pool)
            .await
            .unwrap();

        let failed = vote(
            &pool,
            at(IN_FIRST_ROUND),
            &request(&key, Round::First, "a", false),
        )
        .await;

        assert!(matches!(failed, Err(VoteError::Database(_))));
        assert_eq!(votes_in(&pool).await, 0);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_vote_from_the_website_leaves_the_renewal_as_it_is(pool: PgPool) {
        let key = setup(&pool).await;
        fix_duel(&pool).await;
        set_renewal(&pool, &key, &choice("a"), date(1, 15))
            .await
            .unwrap();

        for (moment, round) in [
            (paris(1, 13, 10), Round::First),
            (at(IN_SECOND_ROUND), Round::Second),
        ] {
            let ballot = VoteRequest {
                renewing: Renewing::Untouched,
                ..request(&key, round, "b", false)
            };

            assert_eq!(
                vote(&pool, moment, &ballot).await.unwrap(),
                Recorded::Accepted
            );
            assert_eq!(
                renewal_of(&pool, &key).await,
                Some((choice("a"), date(1, 15)))
            );
        }
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn an_unticked_first_round_vote_stops_the_renewal(pool: PgPool) {
        let key = setup(&pool).await;
        set_renewal(&pool, &key, &choice("a"), date(1, 15))
            .await
            .unwrap();

        vote(
            &pool,
            at(IN_FIRST_ROUND),
            &request(&key, Round::First, "b", false),
        )
        .await
        .unwrap();

        assert_eq!(renewal_of(&pool, &key).await, None);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn an_unticked_duel_vote_stops_the_renewal(pool: PgPool) {
        let key = setup(&pool).await;
        fix_duel(&pool).await;
        set_renewal(&pool, &key, &choice("c"), date(1, 15))
            .await
            .unwrap();

        vote(
            &pool,
            at(IN_SECOND_ROUND),
            &request(&key, Round::Second, "a", false),
        )
        .await
        .unwrap();

        assert_eq!(renewal_of(&pool, &key).await, None);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_finished_renewal_does_not_come_back(pool: PgPool) {
        let key = setup(&pool).await;
        fix_duel(&pool).await;
        set_renewal(&pool, &key, &choice("c"), date(1, 11))
            .await
            .unwrap();

        vote(
            &pool,
            at(IN_SECOND_ROUND),
            &request(&key, Round::Second, "a", true),
        )
        .await
        .unwrap();

        assert_eq!(
            renewal_of(&pool, &key).await,
            Some((choice("a"), date(1, 19)))
        );
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_renewal_on_its_last_day_can_still_restart(pool: PgPool) {
        let key = setup(&pool).await;
        fix_duel(&pool).await;
        set_renewal(&pool, &key, &choice("c"), date(1, 12))
            .await
            .unwrap();

        vote(
            &pool,
            at(IN_SECOND_ROUND),
            &request(&key, Round::Second, "a", true),
        )
        .await
        .unwrap();

        assert_eq!(
            renewal_of(&pool, &key).await,
            Some((choice("c"), date(1, 19)))
        );
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_duel_vote_with_the_option_keeps_the_choice(pool: PgPool) {
        let key = setup(&pool).await;
        fix_duel(&pool).await;
        set_renewal(&pool, &key, &choice("c"), date(1, 15))
            .await
            .unwrap();

        vote(
            &pool,
            at(IN_SECOND_ROUND),
            &request(&key, Round::Second, "a", true),
        )
        .await
        .unwrap();

        assert_eq!(
            renewal_of(&pool, &key).await,
            Some((choice("c"), date(1, 19)))
        );
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_duel_vote_can_start_a_renewal(pool: PgPool) {
        let key = setup(&pool).await;
        fix_duel(&pool).await;

        vote(
            &pool,
            at(IN_SECOND_ROUND),
            &request(&key, Round::Second, "a", true),
        )
        .await
        .unwrap();

        assert_eq!(
            renewal_of(&pool, &key).await,
            Some((choice("a"), date(1, 19)))
        );
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_duel_vote_between_the_real_rounds_keeps_the_choice(pool: PgPool) {
        let key = setup(&pool).await;
        set_finalists(
            &pool,
            &Duel {
                first: id("b"),
                second: id("c"),
            },
        )
        .await
        .unwrap();
        set_renewal(&pool, &key, &choice("b"), date(4, 25))
            .await
            .unwrap();

        vote(
            &pool,
            at(BETWEEN_ROUNDS),
            &request(&key, Round::Second, "c", true),
        )
        .await
        .unwrap();

        assert_eq!(
            renewal_of(&pool, &key).await,
            Some((choice("b"), date(4, 27)))
        );
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_refused_second_vote_changes_no_renewal(pool: PgPool) {
        let key = setup(&pool).await;
        vote(
            &pool,
            at(IN_FIRST_ROUND),
            &request(&key, Round::First, "a", false),
        )
        .await
        .unwrap();
        set_renewal(&pool, &key, &choice("a"), date(1, 15))
            .await
            .unwrap();

        vote(
            &pool,
            at(IN_FIRST_ROUND),
            &request(&key, Round::First, "b", true),
        )
        .await
        .unwrap();
        vote(
            &pool,
            at(IN_FIRST_ROUND),
            &request(&key, Round::First, "b", false),
        )
        .await
        .unwrap();

        assert_eq!(
            renewal_of(&pool, &key).await,
            Some((choice("a"), date(1, 15)))
        );
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_blank_vote_is_stored_in_the_first_round(pool: PgPool) {
        let key = setup(&pool).await;

        let result = vote(&pool, at(IN_FIRST_ROUND), &blank(&key, Round::First, false)).await;

        assert_eq!(result.unwrap(), Recorded::Accepted);
        let stored = sqlx::query_scalar!("SELECT candidate_id FROM votes")
            .fetch_all(&pool)
            .await
            .unwrap();
        assert_eq!(stored, [None]);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_blank_vote_is_stored_in_the_duel(pool: PgPool) {
        let key = setup(&pool).await;
        fix_duel(&pool).await;

        let result = vote(
            &pool,
            at(IN_SECOND_ROUND),
            &blank(&key, Round::Second, false),
        )
        .await;

        assert_eq!(result.unwrap(), Recorded::Accepted);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_blank_vote_between_the_real_rounds_is_stored(pool: PgPool) {
        let key = setup(&pool).await;
        set_finalists(
            &pool,
            &Duel {
                first: id("b"),
                second: id("c"),
            },
        )
        .await
        .unwrap();

        let result = vote(
            &pool,
            at(BETWEEN_ROUNDS),
            &blank(&key, Round::Second, false),
        )
        .await;

        assert_eq!(result.unwrap(), Recorded::Accepted);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_blank_vote_keeps_the_rules_of_the_round(pool: PgPool) {
        let key = setup(&pool).await;

        let closed = vote(&pool, paris(1, 12, 7), &blank(&key, Round::First, false)).await;
        let paused = cast_vote(
            &pool,
            &calendar(),
            at(IN_FIRST_ROUND),
            true,
            &blank(&key, Round::First, false),
        )
        .await;
        let other_round = vote(
            &pool,
            at(IN_FIRST_ROUND),
            &blank(&key, Round::Second, false),
        )
        .await;

        assert!(is_refused(&closed, Refusal::RoundClosed));
        assert!(is_refused(&paused, Refusal::RoundClosed));
        assert!(is_refused(&other_round, Refusal::RoundClosed));
        assert_eq!(votes_in(&pool).await, 0);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_blank_vote_is_the_one_vote_of_the_round(pool: PgPool) {
        let key = setup(&pool).await;

        vote(&pool, at(IN_FIRST_ROUND), &blank(&key, Round::First, false))
            .await
            .unwrap();
        let candidate = vote(
            &pool,
            at(IN_FIRST_ROUND),
            &request(&key, Round::First, "a", false),
        )
        .await;
        let again = vote(&pool, at(IN_FIRST_ROUND), &blank(&key, Round::First, false)).await;

        assert_eq!(candidate.unwrap(), Recorded::AlreadyVoted);
        assert_eq!(again.unwrap(), Recorded::AlreadyVoted);
        assert_eq!(votes_in(&pool).await, 1);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_ticked_blank_vote_renews_blank(pool: PgPool) {
        let key = setup(&pool).await;
        set_renewal(&pool, &key, &choice("a"), date(1, 15))
            .await
            .unwrap();

        vote(&pool, at(IN_FIRST_ROUND), &blank(&key, Round::First, true))
            .await
            .unwrap();

        assert_eq!(
            renewal_of(&pool, &key).await,
            Some((Choice::Blank, date(1, 19)))
        );
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn an_unticked_blank_vote_stops_the_renewal(pool: PgPool) {
        let key = setup(&pool).await;
        set_renewal(&pool, &key, &choice("a"), date(1, 15))
            .await
            .unwrap();

        vote(&pool, at(IN_FIRST_ROUND), &blank(&key, Round::First, false))
            .await
            .unwrap();

        assert_eq!(renewal_of(&pool, &key).await, None);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_blank_duel_vote_can_start_a_renewal(pool: PgPool) {
        let key = setup(&pool).await;
        fix_duel(&pool).await;

        vote(
            &pool,
            at(IN_SECOND_ROUND),
            &blank(&key, Round::Second, true),
        )
        .await
        .unwrap();

        assert_eq!(
            renewal_of(&pool, &key).await,
            Some((Choice::Blank, date(1, 19)))
        );
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_blank_duel_vote_keeps_the_choice_of_a_running_renewal(pool: PgPool) {
        let key = setup(&pool).await;
        fix_duel(&pool).await;
        set_renewal(&pool, &key, &choice("c"), date(1, 15))
            .await
            .unwrap();

        vote(
            &pool,
            at(IN_SECOND_ROUND),
            &blank(&key, Round::Second, true),
        )
        .await
        .unwrap();

        assert_eq!(
            renewal_of(&pool, &key).await,
            Some((choice("c"), date(1, 19)))
        );
    }
}
