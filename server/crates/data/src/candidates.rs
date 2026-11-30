use domain::{ids::CandidateId, tally::Contender};
use jiff::civil::Date;
use jiff_sqlx::ToSqlx;
use sqlx::PgPool;

/// Everything the back-office knows about a candidate.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct CandidateRecord {
    pub id: CandidateId,
    pub name: String,
    pub sex: String,
    pub birth_date: Date,
    pub party: String,
    pub program_url: String,
}

/// A candidate as the back-office and `candidates.json` see them.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct CandidateListing {
    pub record: CandidateRecord,
    pub active: bool,
    pub photo: Option<Vec<u8>>,
    pub logo: Option<Vec<u8>>,
}

/// Adds a candidate, or updates and reactivates an existing one.
///
/// # Errors
///
/// Fails if the database is unreachable.
pub async fn upsert_candidate(
    pool: &PgPool,
    candidate: &CandidateRecord,
) -> Result<(), sqlx::Error> {
    sqlx::query!(
        "INSERT INTO candidates (id, name, sex, birth_date, party, program_url)
         VALUES ($1, $2, $3, $4, $5, $6)
         ON CONFLICT (id) DO UPDATE SET
             name = EXCLUDED.name,
             sex = EXCLUDED.sex,
             birth_date = EXCLUDED.birth_date,
             party = EXCLUDED.party,
             program_url = EXCLUDED.program_url,
             active = TRUE",
        candidate.id.as_str(),
        candidate.name,
        candidate.sex,
        candidate.birth_date.to_sqlx(),
        candidate.party,
        candidate.program_url,
    )
    .execute(pool)
    .await
    .map(|_| ())
}

/// Withdraws a candidate. The row stays, so that the history stays readable.
///
/// # Errors
///
/// Fails if the database is unreachable.
pub async fn deactivate_candidate(pool: &PgPool, id: &CandidateId) -> Result<(), sqlx::Error> {
    sqlx::query!(
        "UPDATE candidates SET active = FALSE WHERE id = $1",
        id.as_str()
    )
    .execute(pool)
    .await
    .map(|_| ())
}

/// The candidates who can receive votes.
///
/// # Errors
///
/// Fails if the database is unreachable.
pub async fn active_contenders(pool: &PgPool) -> Result<Vec<Contender>, sqlx::Error> {
    let rows = sqlx::query!("SELECT id, name, birth_date FROM candidates WHERE active ORDER BY id")
        .fetch_all(pool)
        .await?;
    Ok(rows
        .into_iter()
        .map(|row| Contender {
            id: CandidateId::new(row.id),
            name: row.name,
            birth_date: row.birth_date.to_jiff(),
        })
        .collect())
}

/// Every candidate, withdrawn ones included, since the history still names them.
///
/// # Errors
///
/// Fails if the database is unreachable.
pub async fn all_contenders(pool: &PgPool) -> Result<Vec<Contender>, sqlx::Error> {
    let rows = sqlx::query!("SELECT id, name, birth_date FROM candidates ORDER BY id")
        .fetch_all(pool)
        .await?;
    Ok(rows
        .into_iter()
        .map(|row| Contender {
            id: CandidateId::new(row.id),
            name: row.name,
            birth_date: row.birth_date.to_jiff(),
        })
        .collect())
}

/// Every candidate with their photo and logo, withdrawn ones included.
///
/// # Errors
///
/// Fails if the database is unreachable.
pub async fn all_candidates(pool: &PgPool) -> Result<Vec<CandidateListing>, sqlx::Error> {
    let rows = sqlx::query!(
        "SELECT c.id, c.name, c.sex, c.birth_date, c.party, c.program_url, c.active,
                p.image AS \"photo?\", l.image AS \"logo?\"
         FROM candidates c
         LEFT JOIN candidate_photos p ON p.candidate_id = c.id
         LEFT JOIN candidate_logos l ON l.candidate_id = c.id
         ORDER BY c.id"
    )
    .fetch_all(pool)
    .await?;
    Ok(rows
        .into_iter()
        .map(|row| CandidateListing {
            record: CandidateRecord {
                id: CandidateId::new(row.id),
                name: row.name,
                sex: row.sex,
                birth_date: row.birth_date.to_jiff(),
                party: row.party,
                program_url: row.program_url,
            },
            active: row.active,
            photo: row.photo,
            logo: row.logo,
        })
        .collect())
}

/// Stores the photo of a candidate, in place of the previous one.
///
/// # Errors
///
/// Fails if the database is unreachable or the candidate is unknown.
pub async fn store_photo(
    pool: &PgPool,
    candidate: &CandidateId,
    image: &[u8],
) -> Result<(), sqlx::Error> {
    sqlx::query!(
        "INSERT INTO candidate_photos (candidate_id, image) VALUES ($1, $2)
         ON CONFLICT (candidate_id) DO UPDATE SET image = EXCLUDED.image",
        candidate.as_str(),
        image,
    )
    .execute(pool)
    .await
    .map(|_| ())
}

/// The stored photo of a candidate.
///
/// # Errors
///
/// Fails if the database is unreachable.
pub async fn photo_of(
    pool: &PgPool,
    candidate: &CandidateId,
) -> Result<Option<Vec<u8>>, sqlx::Error> {
    sqlx::query_scalar!(
        "SELECT image FROM candidate_photos WHERE candidate_id = $1",
        candidate.as_str(),
    )
    .fetch_optional(pool)
    .await
}

/// Stores the party logo of a candidate, in place of the previous one.
///
/// # Errors
///
/// Fails if the database is unreachable or the candidate is unknown.
pub async fn store_logo(
    pool: &PgPool,
    candidate: &CandidateId,
    image: &[u8],
) -> Result<(), sqlx::Error> {
    sqlx::query!(
        "INSERT INTO candidate_logos (candidate_id, image) VALUES ($1, $2)
         ON CONFLICT (candidate_id) DO UPDATE SET image = EXCLUDED.image",
        candidate.as_str(),
        image,
    )
    .execute(pool)
    .await
    .map(|_| ())
}

/// The stored party logo of a candidate.
///
/// # Errors
///
/// Fails if the database is unreachable.
pub async fn logo_of(
    pool: &PgPool,
    candidate: &CandidateId,
) -> Result<Option<Vec<u8>>, sqlx::Error> {
    sqlx::query_scalar!(
        "SELECT image FROM candidate_logos WHERE candidate_id = $1",
        candidate.as_str(),
    )
    .fetch_optional(pool)
    .await
}

#[cfg(test)]
mod tests {
    use super::{
        CandidateRecord, active_contenders, all_candidates, all_contenders, deactivate_candidate,
        logo_of, photo_of, store_logo, store_photo, upsert_candidate,
    };
    use crate::testing::{add_candidate, id};
    use jiff::civil;
    use sqlx::PgPool;

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn an_added_candidate_can_receive_votes(pool: PgPool) {
        add_candidate(&pool, "a", 1970).await;

        let contenders = active_contenders(&pool).await.unwrap();

        assert_eq!(contenders.len(), 1);
        assert_eq!(contenders[0].id, id("a"));
        assert_eq!(contenders[0].name, "a");
        assert_eq!(contenders[0].birth_date, civil::date(1970, 1, 1));
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn a_withdrawn_candidate_cannot_receive_votes(pool: PgPool) {
        add_candidate(&pool, "a", 1970).await;
        add_candidate(&pool, "b", 1970).await;

        deactivate_candidate(&pool, &id("a")).await.unwrap();

        let contenders = active_contenders(&pool).await.unwrap();
        assert_eq!(contenders.len(), 1);
        assert_eq!(contenders[0].id, id("b"));
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn adding_an_existing_candidate_updates_and_reactivates_them(pool: PgPool) {
        add_candidate(&pool, "a", 1970).await;
        deactivate_candidate(&pool, &id("a")).await.unwrap();

        upsert_candidate(
            &pool,
            &CandidateRecord {
                id: id("a"),
                name: "Nouveau nom".to_owned(),
                sex: "F".to_owned(),
                birth_date: civil::date(1960, 1, 1),
                party: "Autre parti".to_owned(),
                program_url: "programme2".to_owned(),
            },
        )
        .await
        .unwrap();

        let contenders = active_contenders(&pool).await.unwrap();
        assert_eq!(contenders[0].name, "Nouveau nom");
        let row = sqlx::query!("SELECT sex, party, program_url FROM candidates")
            .fetch_one(&pool)
            .await
            .unwrap();
        assert_eq!(row.party, "Autre parti");
        assert_eq!(row.sex, "F");
        assert_eq!(row.program_url, "programme2");
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn a_withdrawn_candidate_stays_among_all_contenders(pool: PgPool) {
        add_candidate(&pool, "b", 1970).await;
        add_candidate(&pool, "a", 1960).await;
        deactivate_candidate(&pool, &id("b")).await.unwrap();

        let contenders = all_contenders(&pool).await.unwrap();

        assert_eq!(contenders.len(), 2);
        assert_eq!(contenders[0].id, id("a"));
        assert_eq!(contenders[0].name, "a");
        assert_eq!(contenders[0].birth_date, civil::date(1960, 1, 1));
        assert_eq!(contenders[1].id, id("b"));
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn the_listing_shows_every_candidate_with_their_images(pool: PgPool) {
        add_candidate(&pool, "b", 1970).await;
        add_candidate(&pool, "a", 1960).await;
        deactivate_candidate(&pool, &id("b")).await.unwrap();
        store_photo(&pool, &id("a"), b"image").await.unwrap();
        store_logo(&pool, &id("a"), b"logo").await.unwrap();

        let listing = all_candidates(&pool).await.unwrap();

        assert_eq!(listing.len(), 2);
        assert_eq!(listing[0].record.id, id("a"));
        assert_eq!(listing[0].record.party, "Parti");
        assert_eq!(listing[0].record.program_url, "programme");
        assert!(listing[0].active);
        assert_eq!(listing[0].photo.as_deref(), Some(&b"image"[..]));
        assert_eq!(listing[0].logo.as_deref(), Some(&b"logo"[..]));
        assert_eq!(listing[1].record.id, id("b"));
        assert!(!listing[1].active);
        assert_eq!(listing[1].photo, None);
        assert_eq!(listing[1].logo, None);
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn a_new_photo_replaces_the_previous_one(pool: PgPool) {
        add_candidate(&pool, "a", 1970).await;

        store_photo(&pool, &id("a"), b"old").await.unwrap();
        store_photo(&pool, &id("a"), b"new").await.unwrap();

        let photo = photo_of(&pool, &id("a")).await.unwrap();
        assert_eq!(photo.as_deref(), Some(&b"new"[..]));
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn a_candidate_can_have_no_photo(pool: PgPool) {
        add_candidate(&pool, "a", 1970).await;

        assert_eq!(photo_of(&pool, &id("a")).await.unwrap(), None);
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn an_unknown_candidate_cannot_get_a_photo(pool: PgPool) {
        assert!(store_photo(&pool, &id("nobody"), b"image").await.is_err());
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn a_new_logo_replaces_the_previous_one(pool: PgPool) {
        add_candidate(&pool, "a", 1970).await;

        store_logo(&pool, &id("a"), b"old").await.unwrap();
        store_logo(&pool, &id("a"), b"new").await.unwrap();

        let logo = logo_of(&pool, &id("a")).await.unwrap();
        assert_eq!(logo.as_deref(), Some(&b"new"[..]));
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn a_candidate_can_have_no_logo(pool: PgPool) {
        add_candidate(&pool, "a", 1970).await;

        assert_eq!(logo_of(&pool, &id("a")).await.unwrap(), None);
    }

    #[sqlx::test(migrator = "crate::MIGRATOR")]
    async fn an_unknown_candidate_cannot_get_a_logo(pool: PgPool) {
        assert!(store_logo(&pool, &id("nobody"), b"image").await.is_err());
    }
}
