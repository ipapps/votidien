use jiff::Timestamp;
use sqlx::PgPool;

/// The trace left by the backup job.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct BackupRun {
    pub finished_at: Timestamp,
    pub bytes: i64,
}

/// The most recent backup, if any.
///
/// # Errors
///
/// Fails if the database is unreachable.
pub async fn last_backup(pool: &PgPool) -> Result<Option<BackupRun>, sqlx::Error> {
    sqlx::query_as!(
        BackupRun,
        "SELECT finished_at, bytes FROM backup_runs ORDER BY finished_at DESC LIMIT 1"
    )
    .fetch_optional(pool)
    .await
}

/// True while the back-office has paused the vote.
///
/// # Errors
///
/// Fails if the database is unreachable.
pub async fn is_paused(pool: &PgPool) -> Result<bool, sqlx::Error> {
    sqlx::query_scalar!("SELECT paused FROM app_settings")
        .fetch_one(pool)
        .await
}

/// Pauses or resumes the vote.
///
/// # Errors
///
/// Fails if the database is unreachable.
pub async fn set_paused(pool: &PgPool, paused: bool) -> Result<(), sqlx::Error> {
    sqlx::query!("UPDATE app_settings SET paused = $1", paused)
        .execute(pool)
        .await
        .map(|_| ())
}

/// True while the website accepts sign-ins and votes.
///
/// # Errors
///
/// Fails if the database is unreachable.
pub async fn is_web_open(pool: &PgPool) -> Result<bool, sqlx::Error> {
    sqlx::query_scalar!("SELECT web_open FROM app_settings")
        .fetch_one(pool)
        .await
}

/// Opens or closes voting from the website. The app is not concerned.
///
/// # Errors
///
/// Fails if the database is unreachable.
pub async fn set_web_open(pool: &PgPool, open: bool) -> Result<(), sqlx::Error> {
    sqlx::query!("UPDATE app_settings SET web_open = $1", open)
        .execute(pool)
        .await
        .map(|_| ())
}

#[cfg(test)]
mod tests {
    use super::{BackupRun, is_paused, is_web_open, last_backup, set_paused, set_web_open};
    use crate::testing::day;
    use jiff::{Timestamp, tz::Offset};
    use jiff_sqlx::ToSqlx;
    use sqlx::PgPool;

    fn at(number: i8) -> Timestamp {
        Offset::UTC
            .to_timestamp(day(number).at(20, 0, 0, 0))
            .unwrap()
    }

    async fn add_run(pool: &PgPool, number: i8, bytes: i64) {
        sqlx::query!(
            "INSERT INTO backup_runs (day, finished_at, bytes) VALUES ($1, $2, $3)",
            day(number).to_sqlx(),
            at(number).to_sqlx(),
            bytes,
        )
        .execute(pool)
        .await
        .unwrap();
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn there_is_no_backup_at_first(pool: PgPool) {
        assert_eq!(last_backup(&pool).await.unwrap(), None);
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn the_latest_backup_wins(pool: PgPool) {
        add_run(&pool, 11, 10).await;
        add_run(&pool, 12, 20).await;

        assert_eq!(
            last_backup(&pool).await.unwrap(),
            Some(BackupRun {
                finished_at: at(12),
                bytes: 20,
            })
        );
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn the_vote_is_not_paused_by_default(pool: PgPool) {
        assert!(!is_paused(&pool).await.unwrap());
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn a_pause_can_be_set_and_lifted(pool: PgPool) {
        set_paused(&pool, true).await.unwrap();
        assert!(is_paused(&pool).await.unwrap());

        set_paused(&pool, false).await.unwrap();
        assert!(!is_paused(&pool).await.unwrap());
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn the_website_is_closed_until_someone_opens_it(pool: PgPool) {
        assert!(!is_web_open(&pool).await.unwrap());

        set_web_open(&pool, true).await.unwrap();
        assert!(is_web_open(&pool).await.unwrap());
        assert!(!is_paused(&pool).await.unwrap());

        set_web_open(&pool, false).await.unwrap();
        assert!(!is_web_open(&pool).await.unwrap());
    }
}
