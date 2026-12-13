//! Storage layer: every SQL query lives here and is checked at compile time.

pub mod candidates;
pub mod challenges;
pub mod closing;
pub mod duels;
pub mod renewals;
pub mod settings;
pub mod shifts;
#[cfg(test)]
mod testing;
pub mod votes;
pub mod web_days;

use sqlx::{PgPool, migrate::Migrator};

/// The migrations, shared with the tests of the other crates.
pub static MIGRATOR: Migrator = sqlx::migrate!("../../migrations");

/// Applies the migrations that are not in the database yet.
///
/// # Errors
///
/// Fails if the database is unreachable or a migration does not apply.
pub async fn migrate(pool: &PgPool) -> Result<(), sqlx::migrate::MigrateError> {
    MIGRATOR.run(pool).await
}

/// Checks that the database answers.
///
/// # Errors
///
/// Fails if the database is unreachable.
pub async fn ping(pool: &PgPool) -> Result<(), sqlx::Error> {
    sqlx::query_scalar!("SELECT 1 AS \"one!\"")
        .fetch_one(pool)
        .await
        .map(|_: i32| ())
}

#[cfg(test)]
mod tests {
    use super::{MIGRATOR, migrate, ping};
    use sqlx::{PgPool, postgres::PgPoolOptions};
    use std::time::Duration;

    #[sqlx::test(migrations = false)]
    async fn migrations_apply_on_an_empty_database(pool: PgPool) {
        migrate(&pool).await.unwrap();

        let applied = sqlx::query_scalar!(
            "SELECT count(*) AS \"count!\" FROM _sqlx_migrations WHERE success"
        )
        .fetch_one(&pool)
        .await
        .unwrap();
        assert_eq!(usize::try_from(applied).unwrap(), MIGRATOR.iter().count());
    }

    #[sqlx::test(migrations = false)]
    async fn ping_succeeds_on_a_live_database(pool: PgPool) {
        ping(&pool).await.unwrap();
    }

    #[tokio::test]
    async fn ping_fails_when_the_database_is_unreachable() {
        let pool = PgPoolOptions::new()
            .acquire_timeout(Duration::from_millis(100))
            .connect_lazy("postgres://nobody@127.0.0.1:1/none")
            .unwrap();

        assert!(ping(&pool).await.is_err());
    }
}
