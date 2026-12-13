use crate::voting::duel_of;
use data::closing::{Closing, close_round};
use domain::calendar::{Calendar, paris_day};
use jiff::{Timestamp, ToSpan};
use sqlx::PgPool;

/// Closes every round that is due. It also covers yesterday, so that a server
/// restarted after midnight still closes the previous evening. Calling it
/// again changes nothing.
///
/// # Errors
///
/// Fails if the database is unreachable. The next call retries.
pub async fn close_due_rounds(
    pool: &PgPool,
    calendar: &Calendar,
    now: Timestamp,
) -> Result<(), sqlx::Error> {
    let today = paris_day(now);
    for day in [today - 1.days(), today] {
        for round in calendar.rounds_due(day, now) {
            let duel = duel_of(pool, calendar, day, round).await?;
            close_round(
                pool,
                &Closing {
                    day,
                    round,
                    at: now,
                    duel: duel.as_ref(),
                },
            )
            .await?;
        }
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::close_due_rounds;
    use crate::{
        testing::{add_candidate, add_voter, calendar, choice, date, id, paris},
        voting::{Renewing, VoteRequest, cast_vote},
    };
    use data::{
        closing::round_results,
        duels::{duel_on, set_finalists},
        renewals::set_renewal,
    };
    use domain::{
        round::Round,
        tally::{Count, Duel},
    };
    use jiff::civil::Date;
    use sqlx::PgPool;

    fn duel(first: &str, second: &str) -> Duel {
        Duel {
            first: id(first),
            second: id(second),
        }
    }

    async fn setup(pool: &PgPool) {
        add_candidate(pool, "a").await;
        add_candidate(pool, "b").await;
        add_candidate(pool, "c").await;
        let first = add_voter(pool, 'a').await;
        let second = add_voter(pool, 'b').await;
        for (voter, candidate) in [(first, "a"), (second, "b")] {
            cast_vote(
                pool,
                &calendar(),
                paris(1, 12, 10),
                false,
                &VoteRequest {
                    voter,
                    round: Round::First,
                    choice: choice(candidate),
                    renewing: Renewing::Stop,
                },
            )
            .await
            .unwrap();
        }
    }

    async fn closures(pool: &PgPool) -> Vec<(Date, i16)> {
        sqlx::query!("SELECT day, round FROM round_closures ORDER BY day, round")
            .fetch_all(pool)
            .await
            .unwrap()
            .into_iter()
            .map(|row| (row.day.to_jiff(), row.round))
            .collect()
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn nothing_closes_before_eighteen(pool: PgPool) {
        setup(&pool).await;

        close_due_rounds(&pool, &calendar(), paris(1, 12, 17))
            .await
            .unwrap();

        assert_eq!(closures(&pool).await, [(date(1, 11), 1), (date(1, 11), 2)]);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn eighteen_closes_the_first_round_and_fixes_the_duel(pool: PgPool) {
        setup(&pool).await;

        close_due_rounds(&pool, &calendar(), paris(1, 12, 18))
            .await
            .unwrap();

        assert!(closures(&pool).await.contains(&(date(1, 12), 1)));
        assert!(!closures(&pool).await.contains(&(date(1, 12), 2)));
        assert_eq!(
            duel_on(&pool, date(1, 12)).await.unwrap(),
            Some(duel("a", "b"))
        );
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn twenty_closes_the_duel_with_its_renewals(pool: PgPool) {
        setup(&pool).await;
        let renewer = add_voter(&pool, 'c').await;
        let elsewhere = add_voter(&pool, 'd').await;
        set_renewal(&pool, &renewer, &choice("a"), date(1, 12))
            .await
            .unwrap();
        set_renewal(&pool, &elsewhere, &choice("c"), date(1, 12))
            .await
            .unwrap();

        close_due_rounds(&pool, &calendar(), paris(1, 12, 20))
            .await
            .unwrap();

        // `a` renews in both rounds, `c` only in the first and leaves the duel.
        assert_eq!(
            round_results(&pool, date(1, 12), Round::Second)
                .await
                .unwrap(),
            [Count {
                candidate: id("a"),
                direct: 0,
                renewed: 1,
            }]
        );
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_restart_after_midnight_closes_the_previous_evening(pool: PgPool) {
        setup(&pool).await;

        close_due_rounds(&pool, &calendar(), paris(1, 13, 1))
            .await
            .unwrap();

        assert_eq!(closures(&pool).await, [(date(1, 12), 1), (date(1, 12), 2)]);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn between_the_real_rounds_renewals_follow_the_finalists(pool: PgPool) {
        setup(&pool).await;
        set_finalists(&pool, &duel("a", "c")).await.unwrap();
        let renewer = add_voter(&pool, 'c').await;
        set_renewal(&pool, &renewer, &choice("c"), date(4, 20))
            .await
            .unwrap();

        close_due_rounds(&pool, &calendar(), paris(4, 20, 20))
            .await
            .unwrap();

        assert_eq!(
            round_results(&pool, date(4, 20), Round::Second)
                .await
                .unwrap(),
            [Count {
                candidate: id("c"),
                direct: 0,
                renewed: 1,
            }]
        );
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn closing_again_changes_nothing(pool: PgPool) {
        setup(&pool).await;

        close_due_rounds(&pool, &calendar(), paris(1, 12, 20))
            .await
            .unwrap();
        let first_pass = closures(&pool).await;
        close_due_rounds(&pool, &calendar(), paris(1, 12, 21))
            .await
            .unwrap();

        assert_eq!(closures(&pool).await, first_pass);
    }
}
