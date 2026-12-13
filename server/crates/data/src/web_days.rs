//! How much the website is used: totals for each day, linked to nobody.

use domain::round::Round;
use jiff::civil::Date;
use jiff_sqlx::ToSqlx;
use sqlx::PgPool;

/// One day of the website.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct WebDay {
    pub day: Date,
    pub sign_ins: i64,
    pub first_round_votes: i64,
    pub second_round_votes: i64,
}

async fn add(
    pool: &PgPool,
    day: Date,
    sign_ins: i64,
    first_round_votes: i64,
    second_round_votes: i64,
) -> Result<(), sqlx::Error> {
    sqlx::query!(
        "INSERT INTO web_days (day, sign_ins, first_round_votes, second_round_votes)
         VALUES ($1, $2, $3, $4)
         ON CONFLICT (day) DO UPDATE SET
             sign_ins = web_days.sign_ins + excluded.sign_ins,
             first_round_votes = web_days.first_round_votes + excluded.first_round_votes,
             second_round_votes = web_days.second_round_votes + excluded.second_round_votes",
        day.to_sqlx(),
        sign_ins,
        first_round_votes,
        second_round_votes,
    )
    .execute(pool)
    .await
    .map(|_| ())
}

/// Counts one sign-in from the website.
///
/// # Errors
///
/// Fails if the database is unreachable.
pub async fn count_web_sign_in(pool: &PgPool, day: Date) -> Result<(), sqlx::Error> {
    add(pool, day, 1, 0, 0).await
}

/// Counts one vote from the website, without its choice.
///
/// # Errors
///
/// Fails if the database is unreachable.
pub async fn count_web_vote(pool: &PgPool, day: Date, round: Round) -> Result<(), sqlx::Error> {
    match round {
        Round::First => add(pool, day, 0, 1, 0).await,
        Round::Second => add(pool, day, 0, 0, 1).await,
    }
}

/// The last seven days the website was used, the latest first.
///
/// # Errors
///
/// Fails if the database is unreachable.
pub async fn recent_web_days(pool: &PgPool) -> Result<Vec<WebDay>, sqlx::Error> {
    let rows = sqlx::query!(
        "SELECT day, sign_ins, first_round_votes, second_round_votes
         FROM web_days ORDER BY day DESC LIMIT 7"
    )
    .fetch_all(pool)
    .await?;
    Ok(rows
        .into_iter()
        .map(|row| WebDay {
            day: row.day.to_jiff(),
            sign_ins: row.sign_ins,
            first_round_votes: row.first_round_votes,
            second_round_votes: row.second_round_votes,
        })
        .collect())
}

#[cfg(test)]
mod tests {
    use super::{WebDay, count_web_sign_in, count_web_vote, recent_web_days};
    use crate::testing::day;
    use domain::round::Round;
    use sqlx::PgPool;

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn nothing_is_counted_at_first(pool: PgPool) {
        assert_eq!(recent_web_days(&pool).await.unwrap(), []);
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn each_day_keeps_its_own_totals(pool: PgPool) {
        for _ in 0..3 {
            count_web_sign_in(&pool, day(12)).await.unwrap();
        }
        for _ in 0..2 {
            count_web_vote(&pool, day(12), Round::First).await.unwrap();
        }
        count_web_vote(&pool, day(12), Round::Second).await.unwrap();
        count_web_vote(&pool, day(13), Round::Second).await.unwrap();

        assert_eq!(
            recent_web_days(&pool).await.unwrap(),
            [
                WebDay {
                    day: day(13),
                    sign_ins: 0,
                    first_round_votes: 0,
                    second_round_votes: 1,
                },
                WebDay {
                    day: day(12),
                    sign_ins: 3,
                    first_round_votes: 2,
                    second_round_votes: 1,
                },
            ]
        );
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn only_the_last_seven_days_are_read(pool: PgPool) {
        for number in 1..=8 {
            count_web_sign_in(&pool, day(number)).await.unwrap();
        }

        let days = recent_web_days(&pool).await.unwrap();

        assert_eq!(days.len(), 7);
        assert_eq!(days[0].day, day(8));
        assert_eq!(days[6].day, day(2));
    }
}
