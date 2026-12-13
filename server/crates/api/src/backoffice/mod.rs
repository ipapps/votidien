//! The micro back-office. It has no login because it is never on the Internet:
//! `compose.yml` keeps its port on the VPS, behind an SSH tunnel. `local_only`
//! closes the last door, a website acting through the browser at the end of
//! that tunnel.

mod page;

use crate::{
    publishing::{PublishError, candidates_are_published, publish_candidates, site::PublicSite},
    state::Clock,
};
use axum::{
    Form, Router,
    body::Bytes,
    extract::{DefaultBodyLimit, Multipart, Path, Request, State, multipart::MultipartError},
    http::{
        HeaderMap, HeaderValue, StatusCode,
        header::{CONTENT_SECURITY_POLICY, CONTENT_TYPE, HOST, ORIGIN},
    },
    middleware::{self, Next},
    response::{Html, IntoResponse, Redirect, Response},
    routing::{get, post},
};
use data::{
    candidates::{
        CandidateRecord, active_contenders, all_candidates, deactivate_candidate, logo_of,
        photo_of, store_logo, store_photo, upsert_candidate,
    },
    duels::{finalists, set_finalists},
    settings::{BackupRun, is_paused, is_web_open, last_backup, set_paused, set_web_open},
    web_days::recent_web_days,
};
use domain::{
    calendar::Calendar,
    candidate::{Mistake, check_sex, check_sheet},
    ids::CandidateId,
    photo::PhotoFormat,
    tally::Duel,
};
use jiff::{SignedDuration, Timestamp, civil::Date};
use serde::Deserialize;
use sqlx::PgPool;
use std::sync::Arc;

const MAX_PHOTO_BYTES: usize = 5 * 1024 * 1024;
const LOCAL_HOSTS: [&str; 2] = ["localhost", "127.0.0.1"];
const CONTENT_POLICY: &str = "default-src 'none'; img-src 'self'; style-src 'unsafe-inline'; \
                              form-action 'self'; base-uri 'none'; frame-ancestors 'none'";

const BAD_DATE: &str = "La date de naissance n'est pas valide.";
const NOT_AN_IMAGE: &str = "Choisis une image JPEG, PNG ou WebP.";
const UNREADABLE_IMAGE: &str = "Cette image dépasse 5 Mo ou son envoi a été coupé.";
const MISSING_PHOTO: &str = "Chaque candidat doit avoir une photo avant de publier.";
const SAME_FINALIST: &str = "Choisis deux finalistes différents.";
const WITHDRAWN_FINALIST: &str = "Un finaliste doit être encore candidat.";
const FAILURE: &str = "Le serveur n'a pas pu finir. Rien n'a été perdu, réessaie.";

/// What every page of the back-office needs.
#[derive(Clone)]
pub struct BackOffice {
    pub pool: PgPool,
    pub calendar: Calendar,
    pub clock: Arc<dyn Clock>,
    pub site: PublicSite,
}

/// Builds the back-office. Its routes never join the public router.
pub fn backoffice_router(office: BackOffice) -> Router {
    Router::new()
        .route("/", get(show_home))
        .route("/candidates", post(save_candidate))
        .route("/candidates/{id}/withdraw", post(withdraw_candidate))
        .route("/candidates/{id}/photo", get(show_photo).post(upload_photo))
        .route("/candidates/{id}/logo", get(show_logo).post(upload_logo))
        .route("/pause", post(change_pause))
        .route("/web", post(change_web))
        .route("/finalists", post(save_finalists))
        .route("/publish", post(publish))
        .layer(DefaultBodyLimit::max(MAX_PHOTO_BYTES))
        .layer(middleware::from_fn(local_only))
        .with_state(office)
}

/// Refuses what a website could send through the browser of the person behind
/// the tunnel: a forged name that points at this port, or a form from elsewhere.
async fn local_only(request: Request, next: Next) -> Response {
    if !is_local(request.headers()) {
        return StatusCode::FORBIDDEN.into_response();
    }
    let mut response = next.run(request).await;
    response.headers_mut().insert(
        CONTENT_SECURITY_POLICY,
        HeaderValue::from_static(CONTENT_POLICY),
    );
    response
}

fn is_local(headers: &HeaderMap) -> bool {
    let host = headers
        .get(HOST)
        .and_then(|value| value.to_str().ok())
        .unwrap_or_default();
    let name = host.split(':').next().unwrap_or_default();
    let same_origin = headers
        .get(ORIGIN)
        .is_none_or(|origin| *origin == format!("http://{host}").as_str());
    LOCAL_HOSTS.contains(&name) && same_origin
}

#[derive(Debug, thiserror::Error)]
pub enum BackOfficeError {
    #[error("{0}")]
    Refused(&'static str),
    #[error("database: {0}")]
    Database(#[from] sqlx::Error),
    #[error(transparent)]
    Publish(#[from] PublishError),
}

impl IntoResponse for BackOfficeError {
    fn into_response(self) -> Response {
        let (status, message) = match self {
            Self::Refused(message) => (StatusCode::BAD_REQUEST, message),
            Self::Publish(PublishError::MissingPhoto) => (StatusCode::BAD_REQUEST, MISSING_PHOTO),
            Self::Database(_) | Self::Publish(_) => (StatusCode::INTERNAL_SERVER_ERROR, FAILURE),
        };
        (status, Html(page::problem(message))).into_response()
    }
}

/// One backup a day, with two hours of margin for its retries.
const BACKUP_MAX_AGE_HOURS: i64 = 26;

fn backup_is_late(backup: Option<&BackupRun>, now: Timestamp) -> bool {
    backup.is_none_or(|run| {
        now.duration_since(run.finished_at) >= SignedDuration::from_hours(BACKUP_MAX_AGE_HOURS)
    })
}

async fn show_home(State(office): State<BackOffice>) -> Result<Html<String>, BackOfficeError> {
    let now = office.clock.now();
    let backup = last_backup(&office.pool).await?;
    let paused = is_paused(&office.pool).await?;
    let web_open = is_web_open(&office.pool).await?;
    let web_days = recent_web_days(&office.pool).await?;
    let candidates = all_candidates(&office.pool).await?;
    let finalists = finalists(&office.pool).await?;
    let published = candidates_are_published(&candidates, &office.site).await?;
    Ok(Html(page::home(&page::Home {
        phase: &office.calendar.phase_at(now, paused),
        paused,
        web: page::Web {
            open: web_open,
            days: &web_days,
        },
        candidates: &candidates,
        finalists: finalists.as_ref(),
        published,
        backup,
        backup_is_late: backup_is_late(backup.as_ref(), now),
    })))
}

#[derive(Debug, Deserialize)]
struct CandidateForm {
    id: String,
    name: String,
    sex: String,
    birth_date: String,
    party: String,
    program_url: String,
}

const fn mistake_text(mistake: Mistake) -> &'static str {
    match mistake {
        Mistake::Id => "L'identifiant ne prend que des minuscules, des chiffres et des tirets.",
        Mistake::Name => "Le nom est vide ou trop long.",
        Mistake::Party => "Le parti est vide ou trop long.",
        Mistake::ProgramUrl => "Le lien du programme doit commencer par https://.",
        Mistake::Sex => "Le sexe doit être F ou M.",
    }
}

/// Adds a candidate, or updates one. Saving a withdrawn candidate brings them
/// back, which the page says on the button.
async fn save_candidate(
    State(office): State<BackOffice>,
    Form(form): Form<CandidateForm>,
) -> Result<Redirect, BackOfficeError> {
    let (name, party, program_url) = (form.name.trim(), form.party.trim(), form.program_url.trim());
    check_sheet(&form.id, name, party, program_url)
        .and_then(|()| check_sex(&form.sex))
        .map_err(|mistake| BackOfficeError::Refused(mistake_text(mistake)))?;
    let birth_date = form
        .birth_date
        .parse::<Date>()
        .map_err(|_| BackOfficeError::Refused(BAD_DATE))?;
    upsert_candidate(
        &office.pool,
        &CandidateRecord {
            id: CandidateId::new(form.id.as_str()),
            name: name.to_owned(),
            sex: form.sex,
            birth_date,
            party: party.to_owned(),
            program_url: program_url.to_owned(),
        },
    )
    .await?;
    Ok(Redirect::to("/"))
}

async fn withdraw_candidate(
    State(office): State<BackOffice>,
    Path(id): Path<String>,
) -> Result<Redirect, BackOfficeError> {
    deactivate_candidate(&office.pool, &CandidateId::new(id)).await?;
    Ok(Redirect::to("/"))
}

fn stored_image(stored: Option<Vec<u8>>) -> Response {
    let found = stored.and_then(|image| PhotoFormat::detect(&image).map(|format| (format, image)));
    found.map_or_else(
        || StatusCode::NOT_FOUND.into_response(),
        |(format, image)| ([(CONTENT_TYPE, format.content_type())], image).into_response(),
    )
}

async fn show_photo(
    State(office): State<BackOffice>,
    Path(id): Path<String>,
) -> Result<Response, BackOfficeError> {
    let photo = photo_of(&office.pool, &CandidateId::new(id)).await?;
    Ok(stored_image(photo))
}

async fn show_logo(
    State(office): State<BackOffice>,
    Path(id): Path<String>,
) -> Result<Response, BackOfficeError> {
    let logo = logo_of(&office.pool, &CandidateId::new(id)).await?;
    Ok(stored_image(logo))
}

fn unreadable_image(_: MultipartError) -> BackOfficeError {
    BackOfficeError::Refused(UNREADABLE_IMAGE)
}

async fn read_image(form: &mut Multipart) -> Result<Bytes, BackOfficeError> {
    let field = form
        .next_field()
        .await
        .map_err(unreadable_image)?
        .ok_or(BackOfficeError::Refused(NOT_AN_IMAGE))?;
    let image = field.bytes().await.map_err(unreadable_image)?;
    if PhotoFormat::detect(&image).is_none() {
        return Err(BackOfficeError::Refused(NOT_AN_IMAGE));
    }
    Ok(image)
}

async fn upload_photo(
    State(office): State<BackOffice>,
    Path(id): Path<String>,
    mut form: Multipart,
) -> Result<Redirect, BackOfficeError> {
    let image = read_image(&mut form).await?;
    store_photo(&office.pool, &CandidateId::new(id), &image).await?;
    Ok(Redirect::to("/"))
}

async fn upload_logo(
    State(office): State<BackOffice>,
    Path(id): Path<String>,
    mut form: Multipart,
) -> Result<Redirect, BackOfficeError> {
    let image = read_image(&mut form).await?;
    store_logo(&office.pool, &CandidateId::new(id), &image).await?;
    Ok(Redirect::to("/"))
}

#[derive(Debug, Deserialize)]
struct PauseForm {
    paused: bool,
}

async fn change_pause(
    State(office): State<BackOffice>,
    Form(form): Form<PauseForm>,
) -> Result<Redirect, BackOfficeError> {
    set_paused(&office.pool, form.paused).await?;
    Ok(Redirect::to("/"))
}

#[derive(Debug, Deserialize)]
struct WebForm {
    open: bool,
}

async fn change_web(
    State(office): State<BackOffice>,
    Form(form): Form<WebForm>,
) -> Result<Redirect, BackOfficeError> {
    set_web_open(&office.pool, form.open).await?;
    Ok(Redirect::to("/"))
}

#[derive(Debug, Deserialize)]
struct FinalistsForm {
    first: String,
    second: String,
}

async fn save_finalists(
    State(office): State<BackOffice>,
    Form(form): Form<FinalistsForm>,
) -> Result<Redirect, BackOfficeError> {
    let duel = Duel {
        first: CandidateId::new(form.first),
        second: CandidateId::new(form.second),
    };
    if duel.first == duel.second {
        return Err(BackOfficeError::Refused(SAME_FINALIST));
    }
    let running = active_contenders(&office.pool).await?;
    let is_running = |id: &CandidateId| running.iter().any(|contender| contender.id == *id);
    if !(is_running(&duel.first) && is_running(&duel.second)) {
        return Err(BackOfficeError::Refused(WITHDRAWN_FINALIST));
    }
    set_finalists(&office.pool, &duel).await?;
    Ok(Redirect::to("/"))
}

async fn publish(State(office): State<BackOffice>) -> Result<Redirect, BackOfficeError> {
    publish_candidates(&office.pool, &office.site).await?;
    Ok(Redirect::to("/"))
}

#[cfg(test)]
mod tests {
    use super::{BackOffice, FAILURE, MAX_PHOTO_BYTES, backoffice_router, backup_is_late};
    use crate::{
        publishing::site::{CANDIDATES, PublicSite},
        routes::router,
        testing::{FixedClock, add_candidate, calendar, date, id, paris, stand_at},
    };
    use axum::{
        Router,
        body::{Body, to_bytes},
        http::{
            Request, Response, StatusCode,
            header::{CONTENT_SECURITY_POLICY, CONTENT_TYPE, HOST, LOCATION, ORIGIN},
        },
    };
    use data::{
        candidates::{active_contenders, all_candidates, deactivate_candidate, logo_of, photo_of},
        duels::finalists,
        settings::{BackupRun, is_paused, is_web_open},
        web_days::{count_web_sign_in, count_web_vote},
    };
    use domain::{round::Round, tally::Duel};
    use jiff::{SignedDuration, civil};
    use jiff_sqlx::ToSqlx;
    use serde_json::Value;
    use sqlx::PgPool;
    use std::{fs, sync::Arc};
    use tempfile::{TempDir, tempdir};
    use tower::ServiceExt;

    const FORM: &str = "application/x-www-form-urlencoded";
    const JPEG: &[u8] = &[0xFF, 0xD8, 0xFF, 0xE0];
    const BOUNDARY: &str = "boundary";
    const SHEET: &str = "id=jeanne-1&name=+Jeanne+&sex=F&birth_date=1970-03-09&party=Parti\
                         &program_url=https%3A%2F%2Fexample.fr";

    fn office(pool: &PgPool) -> (TempDir, Router) {
        let folder = tempdir().unwrap();
        let office = BackOffice {
            pool: pool.clone(),
            calendar: calendar(),
            clock: Arc::new(FixedClock(paris(1, 12, 10))),
            site: PublicSite::new(folder.path()),
        };
        (folder, backoffice_router(office))
    }

    fn local(method: &str, uri: &str) -> axum::http::request::Builder {
        Request::builder()
            .method(method)
            .uri(uri)
            .header(HOST, "localhost:3001")
    }

    fn form(uri: &str, body: &str) -> Request<Body> {
        local("POST", uri)
            .header(CONTENT_TYPE, FORM)
            .body(Body::from(body.to_owned()))
            .unwrap()
    }

    fn page() -> Request<Body> {
        local("GET", "/").body(Body::empty()).unwrap()
    }

    fn upload(uri: &str, image: &[u8]) -> Request<Body> {
        let mut body = format!(
            "--{BOUNDARY}\r\nContent-Disposition: form-data; name=\"photo\"; \
             filename=\"p.jpg\"\r\n\r\n"
        )
        .into_bytes();
        body.extend_from_slice(image);
        body.extend_from_slice(format!("\r\n--{BOUNDARY}--\r\n").as_bytes());
        multipart(uri, body)
    }

    fn multipart(uri: &str, body: Vec<u8>) -> Request<Body> {
        local("POST", uri)
            .header(
                CONTENT_TYPE,
                format!("multipart/form-data; boundary={BOUNDARY}"),
            )
            .body(Body::from(body))
            .unwrap()
    }

    async fn text(response: Response<Body>) -> String {
        let bytes = to_bytes(response.into_body(), usize::MAX).await.unwrap();
        String::from_utf8(bytes.to_vec()).unwrap()
    }

    async fn send(app: &Router, request: Request<Body>) -> Response<Body> {
        app.clone().oneshot(request).await.unwrap()
    }

    fn assert_back_home(response: &Response<Body>) {
        assert_eq!(response.status(), StatusCode::SEE_OTHER);
        assert_eq!(response.headers()[LOCATION], "/");
    }

    async fn assert_refused(response: Response<Body>, message: &str) {
        assert_eq!(response.status(), StatusCode::BAD_REQUEST);
        assert!(text(response).await.contains(message), "{message}");
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn the_home_page_shows_the_candidates_and_the_day(pool: PgPool) {
        add_candidate(&pool, "a").await;
        let (_folder, app) = office(&pool);

        let response = send(&app, page()).await;

        assert_eq!(response.status(), StatusCode::OK);
        let body = text(response).await;
        assert!(body.contains("2027-01-12, Actif, 1er tour"));
        assert!(body.contains("action=\"/candidates/a/withdraw\""));
        assert!(body.contains("pas encore en ligne"));
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn the_home_page_shows_a_pause_and_the_finalists(pool: PgPool) {
        add_candidate(&pool, "a").await;
        add_candidate(&pool, "b").await;
        let (_folder, app) = office(&pool);
        send(&app, form("/pause", "paused=true")).await;
        send(&app, form("/finalists", "first=b&second=a")).await;

        let body = text(send(&app, page()).await).await;

        assert!(body.contains("En pause"));
        assert!(body.contains("<option value=\"b\" selected>"));
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_candidate_is_added_with_a_clean_sheet(pool: PgPool) {
        let (_folder, app) = office(&pool);

        let response = send(&app, form("/candidates", SHEET)).await;

        assert_back_home(&response);
        let listing = all_candidates(&pool).await.unwrap();
        assert_eq!(listing.len(), 1);
        let record = &listing[0].record;
        assert_eq!(record.id, id("jeanne-1"));
        assert_eq!(record.name, "Jeanne");
        assert_eq!(record.birth_date, civil::date(1970, 3, 9));
        assert_eq!(record.party, "Parti");
        assert_eq!(record.sex, "F");
        assert_eq!(record.program_url, "https://example.fr");
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn saving_a_withdrawn_candidate_brings_them_back(pool: PgPool) {
        let (_folder, app) = office(&pool);
        send(&app, form("/candidates", SHEET)).await;
        deactivate_candidate(&pool, &id("jeanne-1")).await.unwrap();

        send(&app, form("/candidates", SHEET)).await;

        assert_eq!(active_contenders(&pool).await.unwrap().len(), 1);
    }

    #[test]
    fn a_backup_is_late_after_twenty_six_hours() {
        let run = BackupRun {
            finished_at: paris(1, 12, 21),
            bytes: 1,
        };
        let almost =
            run.finished_at + SignedDuration::from_hours(26) - SignedDuration::from_secs(1);
        let late = run.finished_at + SignedDuration::from_hours(26);

        assert!(!backup_is_late(Some(&run), almost));
        assert!(backup_is_late(Some(&run), late));
    }

    #[test]
    fn no_backup_at_all_is_late() {
        assert!(backup_is_late(None, paris(1, 12, 21)));
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn the_home_page_tells_about_the_last_backup(pool: PgPool) {
        let (_folder, app) = office(&pool);
        let before = text(send(&app, page()).await).await;
        sqlx::query!(
            "INSERT INTO backup_runs (day, finished_at, bytes) VALUES ($1, $2, 5000000)",
            date(1, 12).to_sqlx(),
            paris(1, 12, 9).to_sqlx(),
        )
        .execute(&pool)
        .await
        .unwrap();

        let after = text(send(&app, page()).await).await;

        assert!(before.contains("Sauvegarde en retard"));
        assert!(after.contains("Dernière sauvegarde le 12/01/2027 à 09:00, 5 Mo."));
        assert!(!after.contains("Sauvegarde en retard"));
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_wrong_sheet_is_explained_and_stores_nothing(pool: PgPool) {
        let (_folder, app) = office(&pool);
        let wrong = [
            (
                "id=NON&name=J&sex=M&birth_date=1970-03-09&party=P&program_url=https%3A%2F%2Fa",
                "L&#39;identifiant ne prend",
            ),
            (
                "id=a&name=+&sex=M&birth_date=1970-03-09&party=P&program_url=https%3A%2F%2Fa",
                "Le nom est vide",
            ),
            (
                "id=a&name=J&sex=M&birth_date=1970-03-09&party=+&program_url=https%3A%2F%2Fa",
                "Le parti est vide",
            ),
            (
                "id=a&name=J&sex=M&birth_date=1970-03-09&party=P&program_url=ftp%3A%2F%2Fa",
                "Le lien du programme",
            ),
            (
                "id=a&name=J&sex=M&birth_date=hier&party=P&program_url=https%3A%2F%2Fa",
                "La date de naissance",
            ),
            (
                "id=a&name=J&sex=X&birth_date=1970-03-09&party=P&program_url=https%3A%2F%2Fa",
                "Le sexe doit",
            ),
        ];

        for (body, message) in wrong {
            assert_refused(send(&app, form("/candidates", body)).await, message).await;
        }
        assert_eq!(all_candidates(&pool).await.unwrap(), []);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_candidate_is_withdrawn_and_stays_listed(pool: PgPool) {
        add_candidate(&pool, "a").await;
        let (_folder, app) = office(&pool);

        let response = send(&app, form("/candidates/a/withdraw", "")).await;

        assert_back_home(&response);
        assert_eq!(active_contenders(&pool).await.unwrap(), []);
        assert_eq!(all_candidates(&pool).await.unwrap().len(), 1);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_photo_is_stored_and_shown_back(pool: PgPool) {
        add_candidate(&pool, "a").await;
        let (_folder, app) = office(&pool);

        let response = send(&app, upload("/candidates/a/photo", JPEG)).await;

        assert_back_home(&response);
        assert_eq!(
            photo_of(&pool, &id("a")).await.unwrap().as_deref(),
            Some(JPEG)
        );
        let shown = send(
            &app,
            local("GET", "/candidates/a/photo")
                .body(Body::empty())
                .unwrap(),
        )
        .await;
        assert_eq!(shown.status(), StatusCode::OK);
        assert_eq!(shown.headers()[CONTENT_TYPE], "image/jpeg");
        let image = to_bytes(shown.into_body(), usize::MAX).await.unwrap();
        assert_eq!(image.as_ref(), JPEG);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_candidate_without_photo_has_nothing_to_show(pool: PgPool) {
        add_candidate(&pool, "a").await;
        let (_folder, app) = office(&pool);

        let shown = send(
            &app,
            local("GET", "/candidates/a/photo")
                .body(Body::empty())
                .unwrap(),
        )
        .await;

        assert_eq!(shown.status(), StatusCode::NOT_FOUND);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_logo_is_stored_and_shown_back(pool: PgPool) {
        add_candidate(&pool, "a").await;
        let (_folder, app) = office(&pool);

        let response = send(&app, upload("/candidates/a/logo", JPEG)).await;

        assert_back_home(&response);
        assert_eq!(
            logo_of(&pool, &id("a")).await.unwrap().as_deref(),
            Some(JPEG)
        );
        assert_eq!(photo_of(&pool, &id("a")).await.unwrap(), None);
        let shown = send(
            &app,
            local("GET", "/candidates/a/logo")
                .body(Body::empty())
                .unwrap(),
        )
        .await;
        assert_eq!(shown.status(), StatusCode::OK);
        assert_eq!(shown.headers()[CONTENT_TYPE], "image/jpeg");
        let image = to_bytes(shown.into_body(), usize::MAX).await.unwrap();
        assert_eq!(image.as_ref(), JPEG);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_candidate_without_logo_has_nothing_to_show(pool: PgPool) {
        add_candidate(&pool, "a").await;
        let (_folder, app) = office(&pool);

        let shown = send(
            &app,
            local("GET", "/candidates/a/logo")
                .body(Body::empty())
                .unwrap(),
        )
        .await;

        assert_eq!(shown.status(), StatusCode::NOT_FOUND);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_file_that_is_no_logo_is_refused(pool: PgPool) {
        add_candidate(&pool, "a").await;
        let (_folder, app) = office(&pool);

        let response = send(&app, upload("/candidates/a/logo", b"<svg>")).await;

        assert_refused(response, "Choisis une image").await;
        assert_eq!(logo_of(&pool, &id("a")).await.unwrap(), None);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_file_that_is_no_photo_is_refused(pool: PgPool) {
        add_candidate(&pool, "a").await;
        let (_folder, app) = office(&pool);

        let response = send(&app, upload("/candidates/a/photo", b"<svg>")).await;

        assert_refused(response, "Choisis une image").await;
        assert_eq!(photo_of(&pool, &id("a")).await.unwrap(), None);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_form_without_file_is_refused(pool: PgPool) {
        add_candidate(&pool, "a").await;
        let (_folder, app) = office(&pool);
        let empty = format!("--{BOUNDARY}--\r\n").into_bytes();

        let response = send(&app, multipart("/candidates/a/photo", empty)).await;

        assert_refused(response, "Choisis une image").await;
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_photo_of_five_million_bytes_is_accepted(pool: PgPool) {
        add_candidate(&pool, "a").await;
        let (_folder, app) = office(&pool);
        let mut large = JPEG.to_vec();
        large.resize(5_000_000, 0);

        let response = send(&app, upload("/candidates/a/photo", &large)).await;

        assert_back_home(&response);
        assert_eq!(photo_of(&pool, &id("a")).await.unwrap(), Some(large));
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_photo_that_is_too_heavy_is_refused(pool: PgPool) {
        add_candidate(&pool, "a").await;
        let (_folder, app) = office(&pool);
        let heavy = vec![0xFF; MAX_PHOTO_BYTES + 1];

        let response = send(&app, upload("/candidates/a/photo", &heavy)).await;

        assert_refused(response, "dépasse 5 Mo").await;
        assert_eq!(photo_of(&pool, &id("a")).await.unwrap(), None);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_photo_cut_in_the_middle_is_refused(pool: PgPool) {
        add_candidate(&pool, "a").await;
        let (_folder, app) = office(&pool);
        let cut =
            format!("--{BOUNDARY}\r\nContent-Disposition: form-data; name=\"photo\"\r\n\r\nno end")
                .into_bytes();

        let response = send(&app, multipart("/candidates/a/photo", cut)).await;

        assert_refused(response, "dépasse 5 Mo").await;
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn the_vote_is_paused_and_resumed(pool: PgPool) {
        let (_folder, app) = office(&pool);

        assert_back_home(&send(&app, form("/pause", "paused=true")).await);
        assert!(is_paused(&pool).await.unwrap());

        assert_back_home(&send(&app, form("/pause", "paused=false")).await);
        assert!(!is_paused(&pool).await.unwrap());
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn the_website_is_opened_and_closed(pool: PgPool) {
        let (_folder, app) = office(&pool);

        assert_back_home(&send(&app, form("/web", "open=true")).await);
        assert!(is_web_open(&pool).await.unwrap());
        assert!(
            text(send(&app, page()).await)
                .await
                .contains("Fermer le vote sur le web")
        );

        assert_back_home(&send(&app, form("/web", "open=false")).await);
        assert!(!is_web_open(&pool).await.unwrap());
        assert!(
            text(send(&app, page()).await)
                .await
                .contains("Ouvrir le vote sur le web")
        );
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn the_home_page_shows_the_days_of_the_website(pool: PgPool) {
        let (_folder, app) = office(&pool);
        count_web_sign_in(&pool, date(1, 12)).await.unwrap();
        count_web_vote(&pool, date(1, 12), Round::Second)
            .await
            .unwrap();

        let body = text(send(&app, page()).await).await;

        assert!(body.contains("<td>2027-01-12</td><td>1</td><td>0</td><td>1</td>"));
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn the_finalists_are_stored(pool: PgPool) {
        add_candidate(&pool, "a").await;
        add_candidate(&pool, "b").await;
        let (_folder, app) = office(&pool);

        let response = send(&app, form("/finalists", "first=b&second=a")).await;

        assert_back_home(&response);
        assert_eq!(
            finalists(&pool).await.unwrap(),
            Some(Duel {
                first: id("b"),
                second: id("a"),
            })
        );
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_candidate_cannot_face_themselves(pool: PgPool) {
        add_candidate(&pool, "a").await;
        let (_folder, app) = office(&pool);

        let response = send(&app, form("/finalists", "first=a&second=a")).await;

        assert_refused(response, "deux finalistes différents").await;
        assert_eq!(finalists(&pool).await.unwrap(), None);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_withdrawn_candidate_cannot_be_a_finalist(pool: PgPool) {
        add_candidate(&pool, "a").await;
        add_candidate(&pool, "b").await;
        add_candidate(&pool, "c").await;
        deactivate_candidate(&pool, &id("b")).await.unwrap();
        let (_folder, app) = office(&pool);

        for body in ["first=a&second=b", "first=b&second=a"] {
            let response = send(&app, form("/finalists", body)).await;

            assert_refused(response, "encore candidat").await;
        }
        assert_eq!(finalists(&pool).await.unwrap(), None);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn the_publish_button_puts_the_list_online(pool: PgPool) {
        add_candidate(&pool, "a").await;
        let (folder, app) = office(&pool);
        send(&app, upload("/candidates/a/photo", JPEG)).await;

        let response = send(&app, form("/publish", "")).await;

        assert_back_home(&response);
        let file = fs::read(folder.path().join("v1").join(CANDIDATES)).unwrap();
        let list: Value = serde_json::from_slice(&file).unwrap();
        assert_eq!(list["candidates"][0]["id"], "a");
        let body = text(send(&app, page()).await).await;
        assert!(body.contains("La liste en ligne est à jour."));
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn publishing_without_a_photo_says_so(pool: PgPool) {
        add_candidate(&pool, "a").await;
        let (folder, app) = office(&pool);

        let response = send(&app, form("/publish", "")).await;

        assert_refused(response, "avoir une photo").await;
        assert!(!folder.path().join("v1").join(CANDIDATES).exists());
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_refused_disk_is_a_clear_failure(pool: PgPool) {
        let (folder, app) = office(&pool);
        fs::write(folder.path().join("v1"), b"a file in the way").unwrap();

        let response = send(&app, form("/publish", "")).await;

        assert_eq!(response.status(), StatusCode::INTERNAL_SERVER_ERROR);
        assert!(
            text(response)
                .await
                .contains(&super::page::problem(FAILURE))
        );
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_database_failure_is_a_clear_failure(pool: PgPool) {
        let (_folder, app) = office(&pool);
        pool.close().await;

        let response = send(&app, page()).await;

        assert_eq!(response.status(), StatusCode::INTERNAL_SERVER_ERROR);
        assert!(!text(response).await.contains("pool"));
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn another_name_for_this_port_is_refused(pool: PgPool) {
        let (_folder, app) = office(&pool);
        let forged = Request::builder()
            .uri("/")
            .header(HOST, "evil.example:3001")
            .body(Body::empty())
            .unwrap();

        assert_eq!(send(&app, forged).await.status(), StatusCode::FORBIDDEN);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_request_without_host_is_refused(pool: PgPool) {
        let (_folder, app) = office(&pool);
        let bare = Request::builder().uri("/").body(Body::empty()).unwrap();

        assert_eq!(send(&app, bare).await.status(), StatusCode::FORBIDDEN);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_form_from_another_site_is_refused(pool: PgPool) {
        let (_folder, app) = office(&pool);
        let forged = local("POST", "/pause")
            .header(CONTENT_TYPE, FORM)
            .header(ORIGIN, "https://evil.example")
            .body(Body::from("paused=true"))
            .unwrap();

        assert_eq!(send(&app, forged).await.status(), StatusCode::FORBIDDEN);
        assert!(!is_paused(&pool).await.unwrap());
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_form_from_the_page_itself_goes_through(pool: PgPool) {
        let (_folder, app) = office(&pool);
        let own = local("POST", "/pause")
            .header(CONTENT_TYPE, FORM)
            .header(ORIGIN, "http://localhost:3001")
            .body(Body::from("paused=true"))
            .unwrap();

        assert_back_home(&send(&app, own).await);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn the_page_also_answers_on_the_numeric_address(pool: PgPool) {
        let (_folder, app) = office(&pool);
        let numeric = Request::builder()
            .uri("/")
            .header(HOST, "127.0.0.1:3001")
            .body(Body::empty())
            .unwrap();

        assert_eq!(send(&app, numeric).await.status(), StatusCode::OK);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn every_answer_forbids_outside_content(pool: PgPool) {
        let (_folder, app) = office(&pool);

        let response = send(&app, page()).await;

        let policy = response.headers()[CONTENT_SECURITY_POLICY]
            .to_str()
            .unwrap();
        assert!(policy.contains("default-src 'none'"));
        assert!(policy.contains("frame-ancestors 'none'"));
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn the_public_application_has_no_back_office_route(pool: PgPool) {
        let app = router(stand_at(&pool, paris(1, 12, 10)));

        for (method, uri) in [
            ("GET", "/"),
            ("POST", "/publish"),
            ("POST", "/pause"),
            ("POST", "/web"),
            ("POST", "/finalists"),
            ("POST", "/candidates"),
        ] {
            let request = local(method, uri).body(Body::empty()).unwrap();

            assert_eq!(send(&app, request).await.status(), StatusCode::NOT_FOUND);
        }
    }
}
