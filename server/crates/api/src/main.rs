//! Reads the configuration, migrates the database, closes the rounds on time,
//! keeps the public files up to date, and serves the application and the
//! back-office on two separate ports.

use api::{
    auth::{
        attestation::RealAttestation,
        identity::JwksVerifier,
        play_integrity::{PlayEndpoints, PlayIntegrity},
        session::Sessions,
        turnstile::{SITEVERIFY_URL, Turnstile},
    },
    backoffice::{BackOffice, backoffice_router},
    closing::close_due_rounds,
    config::Config,
    heartbeat::Heartbeat,
    limits::Limits,
    publishing::{Publisher, site::PublicSite},
    routes::router,
    state::{AppState, SystemClock},
};
use data::challenges::purge_challenges;
use domain::calendar::Calendar;
use jiff::Timestamp;
use sqlx::{PgPool, postgres::PgPoolOptions};
use std::{env, net::Ipv4Addr, sync::Arc, time::Duration};
use tokio::{net::TcpListener, signal, time};

const HTTP_TIMEOUT: Duration = Duration::from_secs(10);

#[derive(Debug, thiserror::Error)]
enum StartError {
    #[error(transparent)]
    Config(#[from] api::config::ConfigError),
    #[error("database: {0}")]
    Database(#[from] sqlx::Error),
    #[error("migration: {0}")]
    Migration(#[from] sqlx::migrate::MigrateError),
    #[error("network: {0}")]
    Network(#[from] std::io::Error),
    #[error("http client: {0}")]
    Http(#[from] reqwest::Error),
    #[error("Play Integrity key: {0}")]
    PlayKey(#[from] jsonwebtoken::errors::Error),
}

#[tokio::main]
async fn main() -> Result<(), StartError> {
    let config = Config::from_lookup(|name| env::var(name).ok())?;

    let pool = PgPoolOptions::new().connect(&config.database_url).await?;
    data::migrate(&pool).await?;
    let site = PublicSite::new(&config.public_dir);
    let heartbeat = Arc::new(Heartbeat::new(Timestamp::now()));
    tokio::spawn(run_scheduled_tasks(
        pool.clone(),
        config.calendar,
        Publisher::new(site.clone()),
        heartbeat.clone(),
    ));

    let backoffice = TcpListener::bind((Ipv4Addr::UNSPECIFIED, config.backoffice_port)).await?;
    let office = backoffice_router(BackOffice {
        pool: pool.clone(),
        calendar: config.calendar,
        clock: Arc::new(SystemClock),
        site,
    });
    tokio::spawn(async move { axum::serve(backoffice, office).await });

    let client = reqwest::Client::builder().timeout(HTTP_TIMEOUT).build()?;
    let play_integrity = PlayIntegrity::new(
        client.clone(),
        config.android_package.clone(),
        config.play_service_email.clone(),
        config.play_service_key.as_str(),
        PlayEndpoints::google(&config.android_package),
    )?;
    let turnstile = Turnstile::new(
        client.clone(),
        config.turnstile_secret,
        config.web_host,
        SITEVERIFY_URL.to_owned(),
    );
    let state = AppState {
        pool,
        calendar: config.calendar,
        clock: Arc::new(SystemClock),
        sessions: Arc::new(Sessions::new(&config.session_secret)),
        web_clients: Arc::new(config.web_clients.clone()),
        id_tokens: Arc::new(JwksVerifier::new(
            client,
            config.google,
            config.apple,
            config.web_clients,
        )),
        web_origin: config.web_origin,
        attestation: Arc::new(RealAttestation {
            apple_app_id: config.apple_app_id,
            play_integrity,
            turnstile,
        }),
        limits: Arc::new(Limits::new()),
        heartbeat,
        voter_secret: Arc::new(config.voter_secret),
    };

    let listener = TcpListener::bind((Ipv4Addr::UNSPECIFIED, config.port)).await?;
    axum::serve(listener, router(state))
        .with_graceful_shutdown(async {
            // A failed handler leaves the server running until it is killed.
            signal::ctrl_c().await.ok();
        })
        .await?;
    Ok(())
}

/// Runs every second. A failed pass is retried on the next tick, since closing
/// a round twice changes nothing and a failed publication is written again.
/// Only a pass that closed and published beats the heartbeat, so the health
/// probe sees tasks that keep failing.
async fn run_scheduled_tasks(
    pool: PgPool,
    calendar: Calendar,
    mut publisher: Publisher,
    heartbeat: Arc<Heartbeat>,
) {
    let mut ticker = time::interval(Duration::from_secs(1));
    loop {
        ticker.tick().await;
        let now = Timestamp::now();
        let closed = close_due_rounds(&pool, &calendar, now).await;
        purge_challenges(&pool, now).await.ok();
        let publication = publisher.publish_due(&pool, &calendar, now).await;
        if closed.is_ok() && publication.is_ok() {
            heartbeat.beat(now);
        }
    }
}
