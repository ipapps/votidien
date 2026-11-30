use jiff::Timestamp;
use jiff_sqlx::ToSqlx;
use sqlx::PgPool;

/// Stores a one-time challenge.
///
/// # Errors
///
/// Fails if the database is unreachable.
pub async fn store_challenge(
    pool: &PgPool,
    value: &str,
    expires_at: Timestamp,
) -> Result<(), sqlx::Error> {
    sqlx::query!(
        "INSERT INTO auth_challenges (value, expires_at) VALUES ($1, $2)",
        value,
        expires_at.to_sqlx(),
    )
    .execute(pool)
    .await
    .map(|_| ())
}

/// Uses up a challenge. Returns false if it is unknown, expired or already used.
///
/// # Errors
///
/// Fails if the database is unreachable.
pub async fn consume_challenge(
    pool: &PgPool,
    value: &str,
    now: Timestamp,
) -> Result<bool, sqlx::Error> {
    let result = sqlx::query!(
        "DELETE FROM auth_challenges WHERE value = $1 AND expires_at > $2",
        value,
        now.to_sqlx(),
    )
    .execute(pool)
    .await?;
    Ok(result.rows_affected() == 1)
}

/// Removes the challenges that expired without being used.
///
/// # Errors
///
/// Fails if the database is unreachable.
pub async fn purge_challenges(pool: &PgPool, now: Timestamp) -> Result<(), sqlx::Error> {
    sqlx::query!(
        "DELETE FROM auth_challenges WHERE expires_at <= $1",
        now.to_sqlx()
    )
    .execute(pool)
    .await
    .map(|_| ())
}

#[cfg(test)]
mod tests {
    use super::{consume_challenge, purge_challenges, store_challenge};
    use crate::testing::instant;
    use sqlx::PgPool;

    async fn remaining(pool: &PgPool) -> i64 {
        sqlx::query_scalar!("SELECT count(*) AS \"count!\" FROM auth_challenges")
            .fetch_one(pool)
            .await
            .unwrap()
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn a_challenge_works_once(pool: PgPool) {
        store_challenge(&pool, "abc", instant(3)).await.unwrap();

        assert!(consume_challenge(&pool, "abc", instant(2)).await.unwrap());
        assert!(!consume_challenge(&pool, "abc", instant(2)).await.unwrap());
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn an_unknown_challenge_is_refused(pool: PgPool) {
        assert!(!consume_challenge(&pool, "abc", instant(2)).await.unwrap());
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn a_challenge_is_refused_at_its_expiry(pool: PgPool) {
        store_challenge(&pool, "abc", instant(2)).await.unwrap();

        assert!(!consume_challenge(&pool, "abc", instant(2)).await.unwrap());
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn purging_keeps_the_valid_challenges(pool: PgPool) {
        store_challenge(&pool, "expired", instant(2)).await.unwrap();
        store_challenge(&pool, "valid", instant(4)).await.unwrap();

        purge_challenges(&pool, instant(2)).await.unwrap();

        assert_eq!(remaining(&pool).await, 1);
        assert!(consume_challenge(&pool, "valid", instant(3)).await.unwrap());
    }
}
