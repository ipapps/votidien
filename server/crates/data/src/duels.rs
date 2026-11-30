use domain::{ids::CandidateId, tally::Duel};
use jiff::civil::Date;
use jiff_sqlx::ToSqlx;
use sqlx::PgPool;

/// The daily duel of `day`, known once the first round has closed.
///
/// # Errors
///
/// Fails if the database is unreachable.
pub async fn duel_on(pool: &PgPool, day: Date) -> Result<Option<Duel>, sqlx::Error> {
    let row = sqlx::query!(
        "SELECT first_id, second_id FROM duels WHERE day = $1",
        day.to_sqlx()
    )
    .fetch_optional(pool)
    .await?;
    Ok(row.map(|row| Duel {
        first: CandidateId::new(row.first_id),
        second: CandidateId::new(row.second_id),
    }))
}

/// Stores the two real finalists.
///
/// # Errors
///
/// Fails if the database is unreachable, a candidate is unknown, or both are
/// the same candidate.
pub async fn set_finalists(pool: &PgPool, duel: &Duel) -> Result<(), sqlx::Error> {
    sqlx::query!(
        "INSERT INTO finalists (first_id, second_id) VALUES ($1, $2)
         ON CONFLICT (only_row) DO UPDATE SET
             first_id = EXCLUDED.first_id,
             second_id = EXCLUDED.second_id",
        duel.first.as_str(),
        duel.second.as_str(),
    )
    .execute(pool)
    .await
    .map(|_| ())
}

/// The two real finalists, once entered.
///
/// # Errors
///
/// Fails if the database is unreachable.
pub async fn finalists(pool: &PgPool) -> Result<Option<Duel>, sqlx::Error> {
    let row = sqlx::query!("SELECT first_id, second_id FROM finalists")
        .fetch_optional(pool)
        .await?;
    Ok(row.map(|row| Duel {
        first: CandidateId::new(row.first_id),
        second: CandidateId::new(row.second_id),
    }))
}

#[cfg(test)]
mod tests {
    use super::{duel_on, finalists, set_finalists};
    use crate::testing::{add_candidate, day, id};
    use domain::tally::Duel;
    use jiff_sqlx::ToSqlx;
    use sqlx::PgPool;

    fn duel(first: &str, second: &str) -> Duel {
        Duel {
            first: id(first),
            second: id(second),
        }
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn no_day_has_a_duel_before_its_first_round_closes(pool: PgPool) {
        assert_eq!(duel_on(&pool, day(2)).await.unwrap(), None);
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn a_stored_duel_is_found_on_its_day_only(pool: PgPool) {
        add_candidate(&pool, "a", 1970).await;
        add_candidate(&pool, "b", 1970).await;
        sqlx::query!("INSERT INTO duels VALUES ($1, 'a', 'b')", day(2).to_sqlx())
            .execute(&pool)
            .await
            .unwrap();

        assert_eq!(duel_on(&pool, day(2)).await.unwrap(), Some(duel("a", "b")));
        assert_eq!(duel_on(&pool, day(3)).await.unwrap(), None);
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn finalists_are_unknown_until_entered(pool: PgPool) {
        assert_eq!(finalists(&pool).await.unwrap(), None);
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn entering_finalists_again_replaces_them(pool: PgPool) {
        add_candidate(&pool, "a", 1970).await;
        add_candidate(&pool, "b", 1970).await;
        add_candidate(&pool, "c", 1970).await;

        set_finalists(&pool, &duel("a", "b")).await.unwrap();
        set_finalists(&pool, &duel("b", "c")).await.unwrap();

        assert_eq!(finalists(&pool).await.unwrap(), Some(duel("b", "c")));
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn a_candidate_cannot_face_themselves(pool: PgPool) {
        add_candidate(&pool, "a", 1970).await;

        assert!(set_finalists(&pool, &duel("a", "a")).await.is_err());
    }
}
