use domain::{
    ballot::Choice,
    ids::{CandidateId, VoterKey},
    round::Round,
    tally::Duel,
};
use jiff::civil::Date;
use jiff_sqlx::ToSqlx;
use sqlx::{PgExecutor, PgPool};

/// The candidates that a renewal may vote for, or nothing when all of them
/// stand. A daily second round only renews a vote for a candidate of the duel.
pub(crate) fn on_ballot(round: Round, duel: Option<&Duel>) -> Option<Vec<String>> {
    match round {
        Round::First => None,
        Round::Second => Some(duel.map_or_else(Vec::new, |duel| {
            vec![
                duel.first.as_str().to_owned(),
                duel.second.as_str().to_owned(),
            ]
        })),
    }
}

/// Starts renewing a choice, or replaces the current one. A blank choice is
/// renewed as blank.
///
/// # Errors
///
/// Fails if the database is unreachable.
pub async fn set_renewal(
    database: impl PgExecutor<'_>,
    voter: &VoterKey,
    choice: &Choice,
    ends_on: Date,
) -> Result<(), sqlx::Error> {
    sqlx::query!(
        "INSERT INTO renewals (voter_key, candidate_id, ends_on) VALUES ($1, $2, $3)
         ON CONFLICT (voter_key) DO UPDATE SET
             candidate_id = EXCLUDED.candidate_id,
             ends_on = EXCLUDED.ends_on",
        voter.as_str(),
        choice.candidate().map(CandidateId::as_str),
        ends_on.to_sqlx(),
    )
    .execute(database)
    .await
    .map(|_| ())
}

/// Starts renewing, but keeps the choice of a renewal already running: only
/// its end moves.
///
/// # Errors
///
/// Fails if the database is unreachable.
pub async fn start_renewal(
    database: impl PgExecutor<'_>,
    voter: &VoterKey,
    choice: &Choice,
    ends_on: Date,
) -> Result<(), sqlx::Error> {
    sqlx::query!(
        "INSERT INTO renewals (voter_key, candidate_id, ends_on) VALUES ($1, $2, $3)
         ON CONFLICT (voter_key) DO UPDATE SET ends_on = EXCLUDED.ends_on",
        voter.as_str(),
        choice.candidate().map(CandidateId::as_str),
        ends_on.to_sqlx(),
    )
    .execute(database)
    .await
    .map(|_| ())
}

/// The last day of this voter's renewal, or nothing once it is over.
///
/// # Errors
///
/// Fails if the database is unreachable.
pub async fn renewal_end(
    pool: &PgPool,
    voter: &VoterKey,
    today: Date,
) -> Result<Option<Date>, sqlx::Error> {
    sqlx::query_scalar!(
        "SELECT ends_on FROM renewals WHERE voter_key = $1 AND ends_on >= $2",
        voter.as_str(),
        today.to_sqlx(),
    )
    .fetch_optional(pool)
    .await
    .map(|end| end.map(jiff_sqlx::Date::to_jiff))
}

/// Forgets a renewal that is over, so that no later vote brings it back.
///
/// # Errors
///
/// Fails if the database is unreachable.
pub async fn drop_finished_renewal(
    database: impl PgExecutor<'_>,
    voter: &VoterKey,
    today: Date,
) -> Result<(), sqlx::Error> {
    sqlx::query!(
        "DELETE FROM renewals WHERE voter_key = $1 AND ends_on < $2",
        voter.as_str(),
        today.to_sqlx(),
    )
    .execute(database)
    .await
    .map(|_| ())
}

/// Stops renewing.
///
/// # Errors
///
/// Fails if the database is unreachable.
pub async fn clear_renewal(
    database: impl PgExecutor<'_>,
    voter: &VoterKey,
) -> Result<(), sqlx::Error> {
    sqlx::query!("DELETE FROM renewals WHERE voter_key = $1", voter.as_str())
        .execute(database)
        .await
        .map(|_| ())
}

#[cfg(test)]
mod tests {
    use super::{clear_renewal, drop_finished_renewal, renewal_end, set_renewal, start_renewal};
    use crate::testing::{add_candidate, add_voter, choice, day};
    use domain::{ballot::Choice, ids::VoterKey};
    use jiff::civil::Date;
    use sqlx::PgPool;

    async fn renewal_of(pool: &PgPool, voter: &VoterKey) -> Option<(Choice, Date)> {
        sqlx::query!(
            "SELECT candidate_id, ends_on FROM renewals WHERE voter_key = $1",
            voter.as_str()
        )
        .fetch_optional(pool)
        .await
        .unwrap()
        .map(|row| {
            (
                row.candidate_id.as_deref().map_or(Choice::Blank, choice),
                row.ends_on.to_jiff(),
            )
        })
    }

    async fn setup(pool: &PgPool) -> (VoterKey, VoterKey) {
        add_candidate(pool, "a", 1970).await;
        add_candidate(pool, "b", 1970).await;
        (add_voter(pool, 'a').await, add_voter(pool, 'b').await)
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn setting_a_renewal_replaces_the_previous_one(pool: PgPool) {
        let (key, _) = setup(&pool).await;

        set_renewal(&pool, &key, &choice("a"), day(5))
            .await
            .unwrap();
        set_renewal(&pool, &key, &choice("b"), day(9))
            .await
            .unwrap();

        assert_eq!(renewal_of(&pool, &key).await, Some((choice("b"), day(9))));
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn starting_creates_a_renewal(pool: PgPool) {
        let (key, _) = setup(&pool).await;

        start_renewal(&pool, &key, &choice("a"), day(5))
            .await
            .unwrap();

        assert_eq!(renewal_of(&pool, &key).await, Some((choice("a"), day(5))));
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn starting_again_keeps_the_choice_and_moves_the_end(pool: PgPool) {
        let (key, _) = setup(&pool).await;
        set_renewal(&pool, &key, &choice("a"), day(5))
            .await
            .unwrap();

        start_renewal(&pool, &key, &choice("b"), day(9))
            .await
            .unwrap();

        assert_eq!(renewal_of(&pool, &key).await, Some((choice("a"), day(9))));
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn a_renewal_ends_with_its_last_day(pool: PgPool) {
        let (key, other) = setup(&pool).await;
        set_renewal(&pool, &key, &choice("a"), day(19))
            .await
            .unwrap();

        assert_eq!(renewal_end(&pool, &other, day(1)).await.unwrap(), None);
        assert_eq!(
            renewal_end(&pool, &key, day(19)).await.unwrap(),
            Some(day(19))
        );
        assert_eq!(renewal_end(&pool, &key, day(20)).await.unwrap(), None);
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn only_a_finished_renewal_is_forgotten(pool: PgPool) {
        let (key, other) = setup(&pool).await;
        set_renewal(&pool, &key, &choice("a"), day(5))
            .await
            .unwrap();
        set_renewal(&pool, &other, &choice("a"), day(5))
            .await
            .unwrap();

        drop_finished_renewal(&pool, &key, day(5)).await.unwrap();
        assert!(renewal_of(&pool, &key).await.is_some());

        drop_finished_renewal(&pool, &key, day(6)).await.unwrap();
        assert_eq!(renewal_of(&pool, &key).await, None);
        assert!(renewal_of(&pool, &other).await.is_some());
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn clearing_stops_one_voter_only(pool: PgPool) {
        let (key, other) = setup(&pool).await;
        set_renewal(&pool, &key, &choice("a"), day(5))
            .await
            .unwrap();
        set_renewal(&pool, &other, &choice("a"), day(5))
            .await
            .unwrap();

        clear_renewal(&pool, &key).await.unwrap();

        assert_eq!(renewal_of(&pool, &key).await, None);
        assert_eq!(renewal_of(&pool, &other).await, Some((choice("a"), day(5))));
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn a_blank_choice_is_renewed_without_a_candidate(pool: PgPool) {
        let (key, other) = setup(&pool).await;

        set_renewal(&pool, &key, &Choice::Blank, day(5))
            .await
            .unwrap();
        start_renewal(&pool, &other, &Choice::Blank, day(9))
            .await
            .unwrap();

        assert_eq!(renewal_of(&pool, &key).await, Some((Choice::Blank, day(5))));
        assert_eq!(
            renewal_of(&pool, &other).await,
            Some((Choice::Blank, day(9)))
        );
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn a_candidate_can_replace_a_blank_renewal_and_back(pool: PgPool) {
        let (key, _) = setup(&pool).await;
        set_renewal(&pool, &key, &Choice::Blank, day(5))
            .await
            .unwrap();

        set_renewal(&pool, &key, &choice("a"), day(6))
            .await
            .unwrap();
        assert_eq!(renewal_of(&pool, &key).await, Some((choice("a"), day(6))));

        set_renewal(&pool, &key, &Choice::Blank, day(7))
            .await
            .unwrap();
        assert_eq!(renewal_of(&pool, &key).await, Some((Choice::Blank, day(7))));
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn starting_again_keeps_a_blank_choice(pool: PgPool) {
        let (key, _) = setup(&pool).await;
        set_renewal(&pool, &key, &Choice::Blank, day(5))
            .await
            .unwrap();

        start_renewal(&pool, &key, &choice("a"), day(9))
            .await
            .unwrap();

        assert_eq!(renewal_of(&pool, &key).await, Some((Choice::Blank, day(9))));
    }
}
