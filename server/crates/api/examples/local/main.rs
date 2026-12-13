//! The server for trying the whole app on one machine. Nothing here reaches
//! production: an example is never part of the Docker image.
//!
//! It differs from the real server in four ways. Any identity token is
//! accepted and names its voter, any proof of a device or of a browser passes,
//! the clock can be moved with `POST /local/time` to reach a closing without
//! waiting, and it serves the public files itself, with a `Date` header that
//! follows that clock.

use api::{
    auth::{
        AuthFailure,
        attestation::{DeviceAttestation, DeviceProof},
        identity::{IdTokens, WebClients},
        session::Sessions,
    },
    backoffice::{BackOffice, backoffice_router},
    closing::close_due_rounds,
    heartbeat::Heartbeat,
    limits::Limits,
    publishing::{Publisher, site::PublicSite},
    routes::router,
    state::{AppState, Clock},
};
use async_trait::async_trait;
use axum::{
    Router,
    extract::{Path, State},
    http::{HeaderValue, StatusCode, header},
    response::{IntoResponse, Response},
    routing::{get, post},
};
use domain::{
    calendar::{Calendar, Hours},
    identity::{Provider, Secret},
};
use jiff::{
    SignedDuration, Timestamp,
    civil::{Date, Time},
};
use sqlx::{PgPool, postgres::PgPoolOptions};
use std::{
    env,
    net::Ipv4Addr,
    path::PathBuf,
    sync::{Arc, Mutex, PoisonError},
    time::Duration,
};
use tokio::{fs, net::TcpListener, signal, time};

const PORT: u16 = 3000;
const BACKOFFICE_PORT: u16 = 3001;
/// Where the website is served on this machine.
const LOCAL_WEBSITE: &str = "http://localhost:8080";
/// Never a real secret: everything here is thrown away with the local database.
const LOCAL_SECRET: &str = "1111111111111111111111111111111111111111111111111111111111111111";

#[derive(Debug, thiserror::Error)]
enum StartError {
    #[error("{0} is missing or invalid")]
    Setting(&'static str),
    #[error("database: {0}")]
    Database(#[from] sqlx::Error),
    #[error("migration: {0}")]
    Migration(#[from] sqlx::migrate::MigrateError),
    #[error("network: {0}")]
    Network(#[from] std::io::Error),
}

/// A clock that runs from an adjustable shift, so that it keeps ticking.
#[derive(Clone)]
struct LocalClock {
    shift: Arc<Mutex<SignedDuration>>,
}

impl LocalClock {
    fn set(&self, at: Timestamp) {
        let mut shift = self.shift.lock().unwrap_or_else(PoisonError::into_inner);
        *shift = at.duration_since(Timestamp::now());
    }
}

impl Clock for LocalClock {
    fn now(&self) -> Timestamp {
        let shift = self.shift.lock().unwrap_or_else(PoisonError::into_inner);
        Timestamp::now() + *shift
    }
}

/// The token is the name of the voter.
struct AnyToken;

#[async_trait]
impl IdTokens for AnyToken {
    async fn subject(&self, _: Provider, token: &str) -> Result<String, AuthFailure> {
        Ok(token.to_owned())
    }

    async fn web_subject(
        &self,
        provider: Provider,
        token: &str,
        _: &str,
    ) -> Result<String, AuthFailure> {
        self.subject(provider, token).await
    }
}

struct AnyDevice;

#[async_trait]
impl DeviceAttestation for AnyDevice {
    async fn verify(&self, _: &DeviceProof, _: &str, _: Timestamp) -> Result<(), AuthFailure> {
        Ok(())
    }
}

async fn set_time(State(clock): State<LocalClock>, at: String) -> StatusCode {
    match at.trim().parse::<Timestamp>() {
        Ok(at) => {
            clock.set(at);
            StatusCode::NO_CONTENT
        }
        Err(_) => StatusCode::BAD_REQUEST,
    }
}

#[derive(Clone)]
struct PublicFiles {
    root: PathBuf,
    clock: LocalClock,
}

/// Stands for Caddy and the CDN. The app reads the time from this `Date`.
async fn public_file(State(files): State<PublicFiles>, Path(path): Path<String>) -> Response {
    if path.contains("..") {
        return StatusCode::BAD_REQUEST.into_response();
    }
    let date = files
        .clock
        .now()
        .strftime("%a, %d %b %Y %H:%M:%S GMT")
        .to_string();
    let Ok(date) = HeaderValue::from_str(&date) else {
        return StatusCode::INTERNAL_SERVER_ERROR.into_response();
    };
    match fs::read(files.root.join("v1").join(path)).await {
        Ok(bytes) => ([(header::DATE, date)], bytes).into_response(),
        Err(_) => StatusCode::NOT_FOUND.into_response(),
    }
}

async fn run_scheduled_tasks(
    pool: PgPool,
    calendar: Calendar,
    clock: LocalClock,
    mut publisher: Publisher,
    heartbeat: Arc<Heartbeat>,
) {
    let mut ticker = time::interval(Duration::from_secs(1));
    loop {
        ticker.tick().await;
        let now = clock.now();
        let closed = close_due_rounds(&pool, &calendar, now).await;
        let publication = publisher.publish_due(&pool, &calendar, now).await;
        if closed.is_ok() && publication.is_ok() {
            heartbeat.beat(now);
        }
    }
}

fn setting(name: &'static str) -> Result<String, StartError> {
    env::var(name).map_err(|_| StartError::Setting(name))
}

fn calendar() -> Result<Calendar, StartError> {
    let date =
        |year, month, day| Date::new(year, month, day).map_err(|_| StartError::Setting("calendar"));
    let hour = |name, default| {
        env::var(name)
            .unwrap_or_else(|_| String::from(default))
            .parse::<Time>()
            .map_err(|_| StartError::Setting(name))
    };
    Ok(Calendar {
        first_round: date(2027, 4, 18)?,
        second_round: date(2027, 5, 2)?,
        hours: Hours {
            opens: hour("LOCAL_OPENS", "08:00")?,
            first_closes: hour("LOCAL_FIRST_CLOSES", "18:00")?,
            second_closes: hour("LOCAL_SECOND_CLOSES", "20:00")?,
        },
    })
}

#[tokio::main]
async fn main() -> Result<(), StartError> {
    let secret = || Secret::from_hex(LOCAL_SECRET).ok_or(StartError::Setting("secret"));
    let calendar = calendar()?;
    let clock = LocalClock {
        shift: Arc::new(Mutex::new(SignedDuration::ZERO)),
    };
    let pool = PgPoolOptions::new()
        .connect(&setting("DATABASE_URL")?)
        .await?;
    data::migrate(&pool).await?;

    let public_dir = PathBuf::from(setting("PUBLIC_DIR")?);
    let site = PublicSite::new(&public_dir);
    let heartbeat = Arc::new(Heartbeat::new(clock.now()));
    tokio::spawn(run_scheduled_tasks(
        pool.clone(),
        calendar,
        clock.clone(),
        Publisher::new(site.clone()),
        heartbeat.clone(),
    ));

    let office = backoffice_router(BackOffice {
        pool: pool.clone(),
        calendar,
        clock: Arc::new(clock.clone()),
        site,
    });
    let backoffice = TcpListener::bind((Ipv4Addr::LOCALHOST, BACKOFFICE_PORT)).await?;
    tokio::spawn(async move { axum::serve(backoffice, office).await });

    let state = AppState {
        pool,
        calendar,
        clock: Arc::new(clock.clone()),
        sessions: Arc::new(Sessions::new(&secret()?)),
        id_tokens: Arc::new(AnyToken),
        attestation: Arc::new(AnyDevice),
        limits: Arc::new(Limits::new()),
        heartbeat,
        // No real client here: the page shows, but its buttons cannot sign in.
        web_clients: Arc::new(WebClients {
            google: "local".to_owned(),
            apple: "local".to_owned(),
        }),
        web_origin: HeaderValue::from_static(LOCAL_WEBSITE),
        voter_secret: Arc::new(secret()?),
    };
    let files = Router::new()
        .route("/v1/{*path}", get(public_file))
        .with_state(PublicFiles {
            root: public_dir,
            clock: clock.clone(),
        });
    let controls = Router::new()
        .route("/local/time", post(set_time))
        .with_state(clock);

    let listener = TcpListener::bind((Ipv4Addr::LOCALHOST, PORT)).await?;
    axum::serve(listener, router(state).merge(files).merge(controls))
        .with_graceful_shutdown(async {
            signal::ctrl_c().await.ok();
        })
        .await?;
    Ok(())
}
