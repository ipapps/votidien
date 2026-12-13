//! Shared test fixtures.

use crate::{
    auth::{
        AuthFailure,
        attestation::{DeviceAttestation, DeviceProof},
        identity::{IdTokens, WebClients},
        session::Sessions,
    },
    heartbeat::Heartbeat,
    limits::Limits,
    state::{AppState, Clock},
};
use async_trait::async_trait;
use axum::{
    Json, Router,
    http::{HeaderMap, HeaderValue, StatusCode, header::AUTHORIZATION},
};
use data::{
    candidates::{CandidateRecord, upsert_candidate},
    votes::ensure_voter,
};
use domain::{
    ballot::Choice,
    calendar::{Calendar, Hours, paris_instant},
    identity::{Provider, Secret, derive_voter_key},
    ids::{CandidateId, VoterKey},
};
use jiff::{
    Timestamp,
    civil::{self, Date},
};
use jsonwebtoken::{
    Algorithm, EncodingKey, Header, encode,
    jwk::{Jwk, JwkSet},
};
use serde_json::Value;
use sqlx::PgPool;
use std::sync::{
    Arc,
    atomic::{AtomicUsize, Ordering},
};
use tokio::{net::TcpListener, sync::Mutex};

/// A key generated for the tests alone. It protects nothing.
pub const RSA_KEY_PEM: &str = include_str!("test_rsa_key.pem");
const KEY_ID: &str = "test-key";
/// The website that the tests let in.
pub const WEB_ORIGIN: &str = "https://votidien.example";

pub fn rsa_key() -> EncodingKey {
    EncodingKey::from_rsa_pem(RSA_KEY_PEM.as_bytes()).unwrap()
}

/// The public part of the test key, as Google and Apple publish theirs.
pub fn jwks_json() -> Value {
    let mut key = Jwk::from_encoding_key(&rsa_key(), Algorithm::RS256).unwrap();
    key.common.key_id = Some(KEY_ID.to_owned());
    serde_json::to_value(JwkSet { keys: vec![key] }).unwrap()
}

/// An identity token signed with the test key.
pub fn signed_token(claims: &Value) -> String {
    let mut header = Header::new(Algorithm::RS256);
    header.kid = Some(KEY_ID.to_owned());
    encode(&header, claims, &rsa_key()).unwrap()
}

#[derive(Debug, Clone, Default)]
pub struct SeenRequest {
    pub authorization: String,
    pub body: String,
}

/// A local HTTP server that always gives the same answer.
pub struct FakeHttp {
    pub url: String,
    pub calls: Arc<AtomicUsize>,
    seen: Arc<Mutex<SeenRequest>>,
}

impl FakeHttp {
    pub async fn last_request(&self) -> SeenRequest {
        self.seen.lock().await.clone()
    }
}

pub async fn fake_http(status: u16, answer: Value) -> FakeHttp {
    let calls = Arc::new(AtomicUsize::new(0));
    let seen = Arc::new(Mutex::new(SeenRequest::default()));
    let (counter, recorder) = (calls.clone(), seen.clone());
    let app = Router::new().fallback(move |headers: HeaderMap, body: String| {
        let (counter, recorder, answer) = (counter.clone(), recorder.clone(), answer.clone());
        async move {
            counter.fetch_add(1, Ordering::SeqCst);
            let authorization = headers
                .get(AUTHORIZATION)
                .map(|value| value.to_str().unwrap().to_owned())
                .unwrap_or_default();
            *recorder.lock().await = SeenRequest {
                authorization,
                body,
            };
            (StatusCode::from_u16(status).unwrap(), Json(answer))
        }
    });

    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let url = format!("http://{}/", listener.local_addr().unwrap());
    tokio::spawn(async move { axum::serve(listener, app).await.unwrap() });
    FakeHttp { url, calls, seen }
}

pub struct FixedClock(pub Timestamp);

impl Clock for FixedClock {
    fn now(&self) -> Timestamp {
        self.0
    }
}

/// Accepts `good:<sub>`, reports `down` as a failing service, refuses the rest.
struct FakeIdTokens;

#[async_trait]
impl IdTokens for FakeIdTokens {
    async fn subject(&self, _: Provider, token: &str) -> Result<String, AuthFailure> {
        match token.strip_prefix("good:") {
            Some(subject) => Ok(subject.to_owned()),
            None if token == "down" => Err(AuthFailure::Unavailable),
            None => Err(AuthFailure::InvalidToken),
        }
    }

    /// A good token carries its nonce after a `#`: `good:12345#nonce`.
    async fn web_subject(
        &self,
        provider: Provider,
        token: &str,
        nonce: &str,
    ) -> Result<String, AuthFailure> {
        let (token, carried) = token.split_once('#').unwrap_or((token, ""));
        let subject = self.subject(provider, token).await?;
        if carried == nonce {
            Ok(subject)
        } else {
            Err(AuthFailure::InvalidToken)
        }
    }
}

/// Accepts any proof that says `good`, and remembers the nonce it received.
#[derive(Default)]
pub struct FakeAttestation {
    pub seen_nonce: Arc<Mutex<Option<String>>>,
}

#[async_trait]
impl DeviceAttestation for FakeAttestation {
    async fn verify(
        &self,
        proof: &DeviceProof,
        nonce: &str,
        _: Timestamp,
    ) -> Result<(), AuthFailure> {
        *self.seen_nonce.lock().await = Some(nonce.to_owned());
        let value = match proof {
            DeviceProof::Apple { attestation, .. } => attestation,
            DeviceProof::Google { token } => token,
            DeviceProof::Web { ticket } => ticket,
        };
        if value == "good" {
            Ok(())
        } else {
            Err(AuthFailure::InvalidProof)
        }
    }
}

fn voter_secret() -> Secret {
    Secret::from_hex(&"11".repeat(32)).unwrap()
}

/// The voter key the tests' secret gives to a Google account.
pub fn voter_key_of(subject: &str) -> VoterKey {
    derive_voter_key(&voter_secret(), Provider::Google, subject).unwrap()
}

pub fn app_state(pool: &PgPool, now: Timestamp) -> AppState {
    AppState {
        pool: pool.clone(),
        calendar: calendar(),
        clock: Arc::new(FixedClock(now)),
        voter_secret: Arc::new(voter_secret()),
        sessions: Arc::new(Sessions::new(&Secret::from_hex(&"22".repeat(32)).unwrap())),
        id_tokens: Arc::new(FakeIdTokens),
        attestation: Arc::new(FakeAttestation::default()),
        limits: Arc::new(Limits::new()),
        heartbeat: Arc::new(Heartbeat::new(now)),
        web_clients: Arc::new(WebClients {
            google: "google-page".to_owned(),
            apple: "apple-page".to_owned(),
        }),
        web_origin: HeaderValue::from_static(WEB_ORIGIN),
    }
}

/// The application as it stands at a given instant.
pub fn stand_at(pool: &PgPool, now: Timestamp) -> AppState {
    app_state(pool, now)
}

pub fn date(month: i8, day: i8) -> Date {
    civil::date(2027, month, day)
}

pub fn calendar() -> Calendar {
    let time = |hour| civil::time(hour, 0, 0, 0);
    Calendar {
        first_round: date(4, 18),
        second_round: date(5, 2),
        hours: Hours {
            opens: time(8),
            first_closes: time(18),
            second_closes: time(20),
        },
    }
}

/// An instant given in Paris time.
pub fn paris(month: i8, day: i8, hour: i8) -> Timestamp {
    paris_instant(date(month, day), civil::time(hour, 0, 0, 0)).unwrap()
}

pub fn id(value: &str) -> CandidateId {
    CandidateId::new(value)
}

/// A vote for a candidate, as a choice.
pub fn choice(value: &str) -> Choice {
    Choice::Candidate(id(value))
}

pub async fn add_candidate(pool: &PgPool, value: &str) {
    upsert_candidate(
        pool,
        &CandidateRecord {
            id: id(value),
            name: value.to_owned(),
            sex: "M".to_owned(),
            birth_date: civil::date(1970, 1, 1),
            party: "Parti".to_owned(),
            program_url: "programme".to_owned(),
        },
    )
    .await
    .unwrap();
}

pub async fn add_voter(pool: &PgPool, digit: char) -> VoterKey {
    let key = VoterKey::from_hex(&digit.to_string().repeat(64)).unwrap();
    ensure_voter(pool, &key, date(1, 1)).await.unwrap();
    key
}

pub async fn votes_in(pool: &PgPool) -> i64 {
    sqlx::query_scalar!("SELECT count(*) AS \"count!\" FROM votes")
        .fetch_one(pool)
        .await
        .unwrap()
}

/// The renewal of a voter, as choice and last day.
pub async fn renewal_of(pool: &PgPool, voter: &VoterKey) -> Option<(Choice, Date)> {
    sqlx::query!(
        "SELECT candidate_id, ends_on FROM renewals WHERE voter_key = $1",
        voter.as_str()
    )
    .fetch_optional(pool)
    .await
    .unwrap()
    .map(|row| {
        (
            row.candidate_id.as_deref().map_or(Choice::Blank, choice),
            row.ends_on.to_jiff(),
        )
    })
}
