use crate::{
    auth::{
        attestation::DeviceAttestation,
        identity::{IdTokens, WebClients},
        session::Sessions,
    },
    heartbeat::Heartbeat,
    limits::Limits,
};
use axum::http::HeaderValue;
use domain::{calendar::Calendar, identity::Secret};
use jiff::Timestamp;
use sqlx::PgPool;
use std::sync::Arc;

/// Reads the time. Tests replace it to stand at any moment of the election.
pub trait Clock: Send + Sync {
    fn now(&self) -> Timestamp;
}

/// The real time.
#[derive(Debug, Clone, Copy)]
pub struct SystemClock;

impl Clock for SystemClock {
    fn now(&self) -> Timestamp {
        Timestamp::now()
    }
}

/// What every route needs.
#[derive(Clone)]
pub struct AppState {
    pub pool: PgPool,
    pub calendar: Calendar,
    pub clock: Arc<dyn Clock>,
    pub voter_secret: Arc<Secret>,
    pub sessions: Arc<Sessions>,
    pub id_tokens: Arc<dyn IdTokens>,
    pub attestation: Arc<dyn DeviceAttestation>,
    pub limits: Arc<Limits>,
    /// Shared with the scheduled tasks, which beat it after each good pass.
    pub heartbeat: Arc<Heartbeat>,
    /// Shown in the deletion page, so that Apple and Google know who asks.
    pub web_clients: Arc<WebClients>,
    /// The only website whose pages may call this server.
    pub web_origin: HeaderValue,
}

#[cfg(test)]
mod tests {
    use super::{Clock, SystemClock};
    use jiff::{SignedDuration, Timestamp};

    #[test]
    fn the_system_clock_gives_the_current_time() {
        let difference = SystemClock.now().duration_since(Timestamp::now());

        assert!(difference.abs() < SignedDuration::from_secs(5));
    }
}
