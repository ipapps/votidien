use crate::{
    auth::{
        AuthFailure,
        attestation::DeviceProof,
        attestation_nonce,
        session::{Channel, SESSION_DAYS, Session},
    },
    erasure,
    limits::Client,
    state::AppState,
    voting::{Renewing, VoteError, VoteRequest, cast_vote},
    web::{session_cookie, session_token, voting_page_only},
};
use axum::{
    Json, Router,
    extract::{DefaultBodyLimit, FromRequestParts, State},
    http::{
        HeaderMap, StatusCode,
        header::{AUTHORIZATION, SET_COOKIE},
        request::Parts,
    },
    response::{IntoResponse, Response},
    routing::{delete, get, post},
};
use data::{
    challenges::{consume_challenge, store_challenge},
    renewals::{clear_renewal, renewal_end},
    settings::{is_paused, is_web_open},
    votes::{Recorded, delete_voter, ensure_voter, has_voted},
    web_days::{count_web_sign_in, count_web_vote},
};
use domain::{
    ballot::{Choice, Refusal},
    calendar::{paris_day, utc_text},
    identity::{Provider, derive_voter_key},
    ids::{CandidateId, VoterKey},
    round::Round,
};
use jiff::SignedDuration;
use serde::{Deserialize, Serialize};
use serde_json::json;
use std::future::ready;

/// An App Attest object and an identity token fit far below this.
const MAX_BODY_BYTES: usize = 32 * 1024;
const CHALLENGE_BYTES: usize = 32;
const CHALLENGE_MINUTES: i64 = 5;
const FORWARDED_FOR: &str = "x-forwarded-for";
/// The foreign key from a vote to its voter.
const VOTER_OF_A_VOTE: &str = "votes_voter_key_fkey";

/// Builds the application. Tests call it directly, without opening a port.
pub fn router(state: AppState) -> Router {
    // The only routes that the voting page may call.
    let shared_with_the_page = Router::new()
        .route("/v1/auth/challenge", post(new_challenge))
        .route("/v1/auth", post(login))
        .route("/v1/vote", post(vote))
        .route("/v1/me/today", get(my_day))
        .layer(voting_page_only(state.web_origin.clone()));
    Router::new()
        .merge(shared_with_the_page)
        .route("/health", get(health))
        .route("/v1/me", delete(forget_me))
        .route("/v1/me/reconduction", delete(stop_renewal))
        .route("/v1/erasure", post(erasure::erase_from_web))
        .route("/suppression", get(erasure::page))
        .route("/suppression.css", get(erasure::style))
        .route("/suppression.js", get(erasure::script))
        .layer(DefaultBodyLimit::max(MAX_BODY_BYTES))
        .with_state(state)
}

/// Every failure the app or the voting page can receive. Nothing here reveals who is voting.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ApiError {
    Unauthorized,
    InvalidChallenge,
    InvalidToken,
    InvalidProof,
    InvalidRound,
    UnknownCandidate,
    NotInDuel,
    RoundClosed,
    WebClosed,
    AlreadyVoted,
    TooManyRequests,
    Unavailable,
    Internal,
}

impl ApiError {
    const fn answer(self) -> (StatusCode, &'static str) {
        match self {
            Self::Unauthorized => (StatusCode::UNAUTHORIZED, "unauthorized"),
            Self::InvalidChallenge => (StatusCode::UNAUTHORIZED, "invalid_challenge"),
            Self::InvalidToken => (StatusCode::UNAUTHORIZED, "invalid_token"),
            Self::InvalidProof => (StatusCode::UNAUTHORIZED, "invalid_proof"),
            Self::InvalidRound => (StatusCode::BAD_REQUEST, "invalid_round"),
            Self::UnknownCandidate => (StatusCode::BAD_REQUEST, "unknown_candidate"),
            Self::NotInDuel => (StatusCode::BAD_REQUEST, "not_in_duel"),
            Self::RoundClosed => (StatusCode::FORBIDDEN, "round_closed"),
            Self::WebClosed => (StatusCode::FORBIDDEN, "web_closed"),
            Self::AlreadyVoted => (StatusCode::CONFLICT, "already_voted"),
            Self::TooManyRequests => (StatusCode::TOO_MANY_REQUESTS, "too_many_requests"),
            Self::Unavailable => (StatusCode::SERVICE_UNAVAILABLE, "unavailable"),
            Self::Internal => (StatusCode::INTERNAL_SERVER_ERROR, "internal"),
        }
    }
}

impl IntoResponse for ApiError {
    fn into_response(self) -> Response {
        let (status, error) = self.answer();
        (status, Json(json!({ "error": error }))).into_response()
    }
}

impl From<sqlx::Error> for ApiError {
    fn from(_: sqlx::Error) -> Self {
        Self::Internal
    }
}

impl From<AuthFailure> for ApiError {
    fn from(failure: AuthFailure) -> Self {
        match failure {
            AuthFailure::InvalidToken => Self::InvalidToken,
            AuthFailure::InvalidProof => Self::InvalidProof,
            AuthFailure::Unavailable => Self::Unavailable,
        }
    }
}

impl From<VoteError> for ApiError {
    fn from(error: VoteError) -> Self {
        match error {
            VoteError::Refused(Refusal::RoundClosed) => Self::RoundClosed,
            VoteError::Refused(Refusal::UnknownCandidate) => Self::UnknownCandidate,
            VoteError::Refused(Refusal::NotInDuel) => Self::NotInDuel,
            VoteError::Database(error) if is_erased_voter(&error) => Self::Unauthorized,
            VoteError::Database(_) => Self::Internal,
        }
    }
}

/// An erased voter can still hold a valid session on another phone. Their
/// vote then has no voter to attach to, and the app has to sign in again.
fn is_erased_voter(error: &sqlx::Error) -> bool {
    error
        .as_database_error()
        .and_then(|database| database.constraint())
        == Some(VOTER_OF_A_VOTE)
}

/// The app sends its session in the `Authorization` header.
fn app_token(headers: &HeaderMap) -> Option<&str> {
    headers
        .get(AUTHORIZATION)
        .and_then(|value| value.to_str().ok())
        .and_then(|value| value.strip_prefix("Bearer "))
}

/// Checks a session, which must come the way its channel sends it. A web
/// session copied out of its cookie is worth nothing in a header.
fn open_session(token: &str, channel: Channel, state: &AppState) -> Result<Session, ApiError> {
    let now = state.clock.now();
    let session = state
        .sessions
        .verify(token, now)
        .filter(|session| session.channel == channel)
        .ok_or(ApiError::Unauthorized)?;
    if state.limits.allows_voter(&session.voter, now) {
        Ok(session)
    } else {
        Err(ApiError::TooManyRequests)
    }
}

/// The session of the app, or the one of the voting page.
struct CurrentSession(Session);

impl CurrentSession {
    fn from_parts(parts: &Parts, state: &AppState) -> Result<Self, ApiError> {
        let (token, channel) = app_token(&parts.headers)
            .map(|token| (token, Channel::App))
            .or_else(|| session_token(&parts.headers).map(|token| (token, Channel::Web)))
            .ok_or(ApiError::Unauthorized)?;
        open_session(token, channel, state).map(Self)
    }
}

impl FromRequestParts<AppState> for CurrentSession {
    type Rejection = ApiError;

    fn from_request_parts(
        parts: &mut Parts,
        state: &AppState,
    ) -> impl Future<Output = Result<Self, Self::Rejection>> + Send {
        ready(Self::from_parts(parts, state))
    }
}

/// The voter of the app. A web session opens none of the routes that use it.
struct CurrentVoter(VoterKey);

impl CurrentVoter {
    fn from_parts(parts: &Parts, state: &AppState) -> Result<Self, ApiError> {
        let token = app_token(&parts.headers).ok_or(ApiError::Unauthorized)?;
        open_session(token, Channel::App, state).map(|session| Self(session.voter))
    }
}

impl FromRequestParts<AppState> for CurrentVoter {
    type Rejection = ApiError;

    fn from_request_parts(
        parts: &mut Parts,
        state: &AppState,
    ) -> impl Future<Output = Result<Self, Self::Rejection>> + Send {
        ready(Self::from_parts(parts, state))
    }
}

/// A sign-in request within the limit. These routes write to the database
/// before knowing anybody, so they are counted by address, which goes no
/// further than this function.
pub(crate) struct SignInSlot;

impl SignInSlot {
    fn from_parts(parts: &Parts, state: &AppState) -> Result<Self, ApiError> {
        let forwarded = parts
            .headers
            .get(FORWARDED_FOR)
            .and_then(|value| value.to_str().ok());
        let client = Client::from_forwarded_for(forwarded);
        if state.limits.allows_sign_in(client, state.clock.now()) {
            Ok(Self)
        } else {
            Err(ApiError::TooManyRequests)
        }
    }
}

impl FromRequestParts<AppState> for SignInSlot {
    type Rejection = ApiError;

    fn from_request_parts(
        parts: &mut Parts,
        state: &AppState,
    ) -> impl Future<Output = Result<Self, Self::Rejection>> + Send {
        ready(Self::from_parts(parts, state))
    }
}

/// What the outside probe watches: the database answers, and the rounds are
/// closed and the files published on time.
async fn health(State(state): State<AppState>) -> StatusCode {
    let on_time = !state.heartbeat.is_stale(state.clock.now());
    match data::ping(&state.pool).await {
        Ok(()) if on_time => StatusCode::OK,
        _ => StatusCode::SERVICE_UNAVAILABLE,
    }
}

#[derive(Debug, Serialize)]
struct ChallengeResponse {
    challenge: String,
}

async fn new_challenge(
    State(state): State<AppState>,
    _: SignInSlot,
) -> Result<Json<ChallengeResponse>, ApiError> {
    let mut bytes = [0_u8; CHALLENGE_BYTES];
    getrandom::fill(&mut bytes).map_err(|_| ApiError::Internal)?;
    let challenge = hex::encode(bytes);

    let expires_at = state.clock.now() + SignedDuration::from_mins(CHALLENGE_MINUTES);
    store_challenge(&state.pool, &challenge, expires_at).await?;
    Ok(Json(ChallengeResponse { challenge }))
}

#[derive(Debug, Clone, Copy, Deserialize)]
#[serde(rename_all = "lowercase")]
pub(crate) enum ProviderBody {
    Google,
    Apple,
}

impl From<ProviderBody> for Provider {
    fn from(provider: ProviderBody) -> Self {
        match provider {
            ProviderBody::Google => Self::Google,
            ProviderBody::Apple => Self::Apple,
        }
    }
}

#[derive(Debug, Deserialize)]
#[serde(tag = "platform", rename_all = "lowercase")]
enum ProofBody {
    Ios {
        #[serde(rename = "keyId")]
        key_id: String,
        attestation: String,
    },
    Android {
        token: String,
    },
    Web {
        turnstile: String,
    },
}

impl From<ProofBody> for DeviceProof {
    fn from(proof: ProofBody) -> Self {
        match proof {
            ProofBody::Ios {
                key_id,
                attestation,
            } => Self::Apple {
                key_id,
                attestation,
            },
            ProofBody::Android { token } => Self::Google { token },
            ProofBody::Web { turnstile } => Self::Web { ticket: turnstile },
        }
    }
}

#[derive(Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
struct LoginBody {
    provider: ProviderBody,
    id_token: String,
    challenge: String,
    proof: ProofBody,
}

#[derive(Debug, Serialize)]
#[serde(rename_all = "camelCase")]
struct LoginResponse {
    token: String,
    expires_in_days: i64,
}

/// Checks the challenge, the account and the proof, in that order. The `sub`
/// only exists here, in memory, long enough to compute the voter's key.
///
/// The app receives its session in the answer. The voting page receives it in
/// a cookie that its script cannot read, and an empty answer.
async fn login(
    State(state): State<AppState>,
    _: SignInSlot,
    Json(body): Json<LoginBody>,
) -> Result<Response, ApiError> {
    let now = state.clock.now();
    let proof = DeviceProof::from(body.proof);
    let channel = proof.channel();
    refuse_closed_web(&state, channel).await?;
    if !consume_challenge(&state.pool, &body.challenge, now).await? {
        return Err(ApiError::InvalidChallenge);
    }
    let provider = Provider::from(body.provider);
    let subject = match channel {
        Channel::App => state.id_tokens.subject(provider, &body.id_token).await?,
        Channel::Web => {
            state
                .id_tokens
                .web_subject(provider, &body.id_token, &body.challenge)
                .await?
        }
    };
    let nonce = attestation_nonce(&body.challenge, &body.id_token);
    state.attestation.verify(&proof, &nonce, now).await?;

    let voter =
        derive_voter_key(&state.voter_secret, provider, &subject).ok_or(ApiError::Internal)?;
    ensure_voter(&state.pool, &voter, paris_day(now)).await?;
    let token = state
        .sessions
        .issue(&voter, channel, now)
        .map_err(|_| ApiError::Internal)?;
    match channel {
        Channel::App => Ok(Json(LoginResponse {
            token,
            expires_in_days: SESSION_DAYS,
        })
        .into_response()),
        Channel::Web => {
            count_web_sign_in(&state.pool, paris_day(now)).await?;
            let cookie = [(SET_COOKIE, session_cookie(&token))];
            Ok((StatusCode::NO_CONTENT, cookie).into_response())
        }
    }
}

/// The website has its own switch. The app never depends on it.
async fn refuse_closed_web(state: &AppState, channel: Channel) -> Result<(), ApiError> {
    if channel == Channel::Web && !is_web_open(&state.pool).await? {
        Err(ApiError::WebClosed)
    } else {
        Ok(())
    }
}

/// `{"round": 1, "candidateId": "a"}` or `{"round": 1, "blank": true}`, with an
/// optional `renew`: true or false where the ballot has the box, null where it
/// has none. An old app only knows the first form.
#[derive(Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
struct VoteBody {
    round: i16,
    #[serde(default)]
    candidate_id: Option<String>,
    #[serde(default)]
    blank: bool,
    #[serde(default)]
    renew: Option<bool>,
}

/// A body names a candidate or asks for a blank vote: both at once, or
/// neither, is no choice at all.
fn choice_of(candidate_id: Option<String>, blank: bool) -> Option<Choice> {
    match (candidate_id, blank) {
        (Some(candidate), false) => Some(Choice::Candidate(CandidateId::new(candidate))),
        (None, true) => Some(Choice::Blank),
        (Some(_), true) | (None, false) => None,
    }
}

/// The website cannot tell a voter that their renewal ends, so it has no box
/// for it, and what it might send about one is ignored. The duel of the app has
/// no box either: it sends null, and a running renewal goes on as it was.
const fn renewing_of(channel: Channel, ticked: Option<bool>) -> Renewing {
    match (channel, ticked) {
        (Channel::Web, _) | (Channel::App, None) => Renewing::Untouched,
        (Channel::App, Some(true)) => Renewing::Start,
        (Channel::App, Some(false)) => Renewing::Stop,
    }
}

async fn vote(
    State(state): State<AppState>,
    CurrentSession(Session { voter, channel }): CurrentSession,
    Json(body): Json<VoteBody>,
) -> Result<StatusCode, ApiError> {
    let now = state.clock.now();
    if !state.limits.allows_vote(&voter, now) {
        return Err(ApiError::TooManyRequests);
    }
    refuse_closed_web(&state, channel).await?;
    let round = Round::from_number(body.round).ok_or(ApiError::InvalidRound)?;
    let choice = choice_of(body.candidate_id, body.blank).ok_or(ApiError::UnknownCandidate)?;
    let paused = is_paused(&state.pool).await?;
    let request = VoteRequest {
        voter,
        round,
        choice,
        renewing: renewing_of(channel, body.renew),
    };
    let recorded = cast_vote(&state.pool, &state.calendar, now, paused, &request).await?;
    match recorded {
        Recorded::Accepted => {
            if channel == Channel::Web {
                // The vote is stored: a total that fails must not say otherwise.
                let _counted = count_web_vote(&state.pool, paris_day(now), round).await;
            }
            Ok(StatusCode::CREATED)
        }
        Recorded::AlreadyVoted => Err(ApiError::AlreadyVoted),
    }
}

#[derive(Debug, Serialize)]
#[serde(rename_all = "camelCase")]
struct MyDay {
    voted_round1: bool,
    voted_round2: bool,
    renewing: bool,
    renewal_ends_at: Option<String>,
}

/// Tells the app what is left to do today, without saying for whom the voter
/// voted. The end of the renewal lets the phone ring by itself.
///
/// The voting page asks here as it opens, signed in or not, so it learns at
/// once that the website is closed. Only the app sends a header.
async fn my_day(
    State(state): State<AppState>,
    headers: HeaderMap,
    session: Result<CurrentSession, ApiError>,
) -> Result<Json<MyDay>, ApiError> {
    if app_token(&headers).is_none() {
        refuse_closed_web(&state, Channel::Web).await?;
    }
    let CurrentSession(Session { voter, .. }) = session?;
    let day = paris_day(state.clock.now());
    let renewal = renewal_end(&state.pool, &voter, day).await?;
    Ok(Json(MyDay {
        voted_round1: has_voted(&state.pool, &voter, day, Round::First).await?,
        voted_round2: has_voted(&state.pool, &voter, day, Round::Second).await?,
        renewing: renewal.is_some(),
        renewal_ends_at: renewal
            .and_then(|last_day| state.calendar.renewal_finished_at(last_day))
            .map(utc_text),
    }))
}

async fn stop_renewal(
    State(state): State<AppState>,
    CurrentVoter(voter): CurrentVoter,
) -> Result<StatusCode, ApiError> {
    clear_renewal(&state.pool, &voter).await?;
    Ok(StatusCode::NO_CONTENT)
}

async fn forget_me(
    State(state): State<AppState>,
    CurrentVoter(voter): CurrentVoter,
) -> Result<StatusCode, ApiError> {
    delete_voter(&state.pool, &voter).await?;
    Ok(StatusCode::NO_CONTENT)
}

#[cfg(test)]
mod tests {
    use super::{ApiError, router};
    use crate::{
        auth::{AuthFailure, attestation_nonce},
        testing::{
            FakeAttestation, add_candidate, app_state, choice, date, paris, renewal_of, stand_at,
            voter_key_of, votes_in,
        },
        voting::VoteError,
    };
    use axum::{
        body::{Body, to_bytes},
        http::{Request, StatusCode, header::AUTHORIZATION},
        response::IntoResponse,
    };
    use data::{
        closing::{Closing, close_round, round_results},
        renewals::set_renewal,
        settings::set_paused,
    };
    use domain::{
        ballot::{Choice, Refusal},
        ids::VoterKey,
        round::Round,
        tally::Duel,
    };
    use jiff::{SignedDuration, Timestamp};
    use serde_json::{Value, json};
    use sqlx::{PgPool, postgres::PgPoolOptions};
    use std::time::Duration;
    use tower::ServiceExt;

    const IN_FIRST_ROUND: fn() -> Timestamp = || paris(1, 12, 10);

    struct Answer {
        status: StatusCode,
        body: Value,
    }

    async fn call(pool: &PgPool, now: Timestamp, request: Request<Body>) -> Answer {
        let response = router(stand_at(pool, now)).oneshot(request).await.unwrap();
        let status = response.status();
        let bytes = to_bytes(response.into_body(), 1024 * 1024).await.unwrap();
        Answer {
            status,
            body: serde_json::from_slice(&bytes).unwrap_or(Value::Null),
        }
    }

    fn post(path: &str, token: Option<&str>, body: &Value) -> Request<Body> {
        let mut request = Request::post(path).header("content-type", "application/json");
        if let Some(token) = token {
            request = request.header(AUTHORIZATION, format!("Bearer {token}"));
        }
        request.body(Body::from(body.to_string())).unwrap()
    }

    fn get(path: &str, token: &str) -> Request<Body> {
        Request::get(path)
            .header(AUTHORIZATION, format!("Bearer {token}"))
            .body(Body::empty())
            .unwrap()
    }

    fn delete(path: &str, token: &str) -> Request<Body> {
        Request::delete(path)
            .header(AUTHORIZATION, format!("Bearer {token}"))
            .body(Body::empty())
            .unwrap()
    }

    async fn challenge(pool: &PgPool) -> String {
        let answer = call(
            pool,
            IN_FIRST_ROUND(),
            Request::post("/v1/auth/challenge")
                .body(Body::empty())
                .unwrap(),
        )
        .await;
        answer.body["challenge"].as_str().unwrap().to_owned()
    }

    fn login_body(challenge: &str, id_token: &str, device: &str) -> Value {
        json!({
            "provider": "google",
            "idToken": id_token,
            "challenge": challenge,
            "proof": {"platform": "android", "token": device},
        })
    }

    async fn login_at(pool: &PgPool, now: Timestamp, sub: &str) -> String {
        let challenge = challenge(pool).await;
        let body = login_body(&challenge, &format!("good:{sub}"), "good");
        let answer = call(pool, now, post("/v1/auth", None, &body)).await;
        answer.body["token"].as_str().unwrap().to_owned()
    }

    async fn login(pool: &PgPool) -> String {
        login_at(pool, IN_FIRST_ROUND(), "12345").await
    }

    async fn vote(pool: &PgPool, now: Timestamp, token: &str, body: &Value) -> Answer {
        call(pool, now, post("/v1/vote", Some(token), body)).await
    }

    async fn candidates(pool: &PgPool) {
        add_candidate(pool, "a").await;
        add_candidate(pool, "b").await;
        add_candidate(pool, "c").await;
    }

    fn first_round_vote(candidate: &str) -> Value {
        json!({"round": 1, "candidateId": candidate})
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn health_is_ok_when_the_database_answers(pool: PgPool) {
        let request = Request::get("/health").body(Body::empty()).unwrap();

        let answer = call(&pool, IN_FIRST_ROUND(), request).await;

        assert_eq!(answer.status, StatusCode::OK);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn health_is_unavailable_when_the_scheduled_tasks_stall(pool: PgPool) {
        let state = stand_at(&pool, IN_FIRST_ROUND());
        state
            .heartbeat
            .beat(IN_FIRST_ROUND() - SignedDuration::from_mins(10));
        let request = Request::get("/health").body(Body::empty()).unwrap();

        let response = router(state).oneshot(request).await.unwrap();

        assert_eq!(response.status(), StatusCode::SERVICE_UNAVAILABLE);
    }

    fn broken_pool() -> PgPool {
        PgPoolOptions::new()
            .acquire_timeout(Duration::from_millis(100))
            .connect_lazy("postgres://nobody@127.0.0.1:1/none")
            .unwrap()
    }

    #[tokio::test]
    async fn health_is_unavailable_when_the_database_is_down() {
        let request = Request::get("/health").body(Body::empty()).unwrap();

        let answer = call(&broken_pool(), IN_FIRST_ROUND(), request).await;

        assert_eq!(answer.status, StatusCode::SERVICE_UNAVAILABLE);
    }

    #[tokio::test]
    async fn a_database_failure_is_an_internal_error_without_details() {
        let answer = call(
            &broken_pool(),
            IN_FIRST_ROUND(),
            Request::post("/v1/auth/challenge")
                .body(Body::empty())
                .unwrap(),
        )
        .await;

        assert_eq!(answer.status, StatusCode::INTERNAL_SERVER_ERROR);
        assert_eq!(answer.body, json!({"error": "internal"}));
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_too_large_body_is_refused(pool: PgPool) {
        let body = json!({"padding": "x".repeat(40 * 1024)});

        let answer = call(&pool, IN_FIRST_ROUND(), post("/v1/auth", None, &body)).await;

        assert_eq!(answer.status, StatusCode::PAYLOAD_TOO_LARGE);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_body_of_the_allowed_size_reaches_the_route(pool: PgPool) {
        let body = json!({"padding": "x".repeat(30 * 1024)});

        let answer = call(&pool, IN_FIRST_ROUND(), post("/v1/auth", None, &body)).await;

        assert_eq!(answer.status, StatusCode::UNPROCESSABLE_ENTITY);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn two_challenges_are_different_and_long(pool: PgPool) {
        let first = challenge(&pool).await;
        let second = challenge(&pool).await;

        assert_ne!(first, second);
        assert_eq!(first.len(), 64);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_login_gives_a_session_of_thirty_days(pool: PgPool) {
        let challenge = challenge(&pool).await;
        let body = login_body(&challenge, "good:12345", "good");

        let answer = call(&pool, IN_FIRST_ROUND(), post("/v1/auth", None, &body)).await;

        assert_eq!(answer.status, StatusCode::OK);
        assert_eq!(answer.body["expiresInDays"], 30);
        assert!(answer.body["token"].is_string());
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_login_stores_only_the_key_and_the_day(pool: PgPool) {
        login(&pool).await;

        let row = sqlx::query!("SELECT voter_key, first_seen FROM voters")
            .fetch_one(&pool)
            .await
            .unwrap();
        assert_eq!(row.voter_key, voter_key_of("12345").as_str());
        assert_eq!(row.first_seen.to_jiff(), date(1, 12));
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn apple_accounts_have_their_own_key(pool: PgPool) {
        let challenge = challenge(&pool).await;
        let mut body = login_body(&challenge, "good:12345", "good");
        body["provider"] = json!("apple");
        body["proof"] = json!({"platform": "ios", "keyId": "k", "attestation": "good"});

        call(&pool, IN_FIRST_ROUND(), post("/v1/auth", None, &body)).await;

        let key = sqlx::query_scalar!("SELECT voter_key FROM voters")
            .fetch_one(&pool)
            .await
            .unwrap();
        assert_ne!(key, voter_key_of("12345").as_str());
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn an_unknown_challenge_is_refused(pool: PgPool) {
        let body = login_body("made-up", "good:12345", "good");

        let answer = call(&pool, IN_FIRST_ROUND(), post("/v1/auth", None, &body)).await;

        assert_eq!(answer.status, StatusCode::UNAUTHORIZED);
        assert_eq!(answer.body["error"], "invalid_challenge");
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_challenge_cannot_be_replayed(pool: PgPool) {
        let challenge = challenge(&pool).await;
        let body = login_body(&challenge, "good:12345", "good");

        call(&pool, IN_FIRST_ROUND(), post("/v1/auth", None, &body)).await;
        let replay = call(&pool, IN_FIRST_ROUND(), post("/v1/auth", None, &body)).await;

        assert_eq!(replay.body["error"], "invalid_challenge");
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_challenge_expires_after_five_minutes(pool: PgPool) {
        let challenge = challenge(&pool).await;
        let body = login_body(&challenge, "good:12345", "good");
        let later = IN_FIRST_ROUND() + SignedDuration::from_mins(5);

        let answer = call(&pool, later, post("/v1/auth", None, &body)).await;

        assert_eq!(answer.body["error"], "invalid_challenge");
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_bad_identity_token_is_refused(pool: PgPool) {
        let challenge = challenge(&pool).await;
        let body = login_body(&challenge, "bad", "good");

        let answer = call(&pool, IN_FIRST_ROUND(), post("/v1/auth", None, &body)).await;

        assert_eq!(answer.status, StatusCode::UNAUTHORIZED);
        assert_eq!(answer.body["error"], "invalid_token");
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_bad_device_proof_is_refused_and_stores_nothing(pool: PgPool) {
        let challenge = challenge(&pool).await;
        let body = login_body(&challenge, "good:12345", "bad");

        let answer = call(&pool, IN_FIRST_ROUND(), post("/v1/auth", None, &body)).await;

        assert_eq!(answer.status, StatusCode::UNAUTHORIZED);
        assert_eq!(answer.body["error"], "invalid_proof");
        let voters = sqlx::query_scalar!("SELECT count(*) AS \"count!\" FROM voters")
            .fetch_one(&pool)
            .await
            .unwrap();
        assert_eq!(voters, 0);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn the_device_proof_is_tied_to_the_challenge_and_the_token(pool: PgPool) {
        let challenge = challenge(&pool).await;
        let attestation = FakeAttestation::default();
        let mut state = app_state(&pool, IN_FIRST_ROUND());
        let seen = attestation.seen_nonce.clone();
        state.attestation = std::sync::Arc::new(attestation);
        let body = login_body(&challenge, "good:12345", "good");

        router(state)
            .oneshot(post("/v1/auth", None, &body))
            .await
            .unwrap();

        assert_eq!(
            seen.lock().await.clone(),
            Some(attestation_nonce(&challenge, "good:12345"))
        );
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn an_unavailable_service_is_reported_as_such(pool: PgPool) {
        let challenge = challenge(&pool).await;
        let body = login_body(&challenge, "down", "good");

        let answer = call(&pool, IN_FIRST_ROUND(), post("/v1/auth", None, &body)).await;

        assert_eq!(answer.status, StatusCode::SERVICE_UNAVAILABLE);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn voting_needs_a_session(pool: PgPool) {
        candidates(&pool).await;
        let body = first_round_vote("a");

        let without = call(&pool, IN_FIRST_ROUND(), post("/v1/vote", None, &body)).await;
        let forged = vote(&pool, IN_FIRST_ROUND(), "forged", &body).await;

        assert_eq!(without.status, StatusCode::UNAUTHORIZED);
        assert_eq!(forged.status, StatusCode::UNAUTHORIZED);
        assert_eq!(votes_in(&pool).await, 0);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_valid_vote_is_created(pool: PgPool) {
        candidates(&pool).await;
        let token = login(&pool).await;

        let answer = vote(&pool, IN_FIRST_ROUND(), &token, &first_round_vote("a")).await;

        assert_eq!(answer.status, StatusCode::CREATED);
        assert_eq!(votes_in(&pool).await, 1);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_second_vote_is_a_conflict(pool: PgPool) {
        candidates(&pool).await;
        let token = login(&pool).await;

        vote(&pool, IN_FIRST_ROUND(), &token, &first_round_vote("a")).await;
        let answer = vote(&pool, IN_FIRST_ROUND(), &token, &first_round_vote("a")).await;

        assert_eq!(answer.status, StatusCode::CONFLICT);
        assert_eq!(answer.body["error"], "already_voted");
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_closed_round_is_forbidden(pool: PgPool) {
        candidates(&pool).await;
        let token = login(&pool).await;

        let answer = vote(&pool, paris(1, 12, 21), &token, &first_round_vote("a")).await;

        assert_eq!(answer.status, StatusCode::FORBIDDEN);
        assert_eq!(answer.body["error"], "round_closed");
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_pause_forbids_voting_until_it_is_lifted(pool: PgPool) {
        candidates(&pool).await;
        let token = login(&pool).await;
        set_paused(&pool, true).await.unwrap();

        let paused = vote(&pool, IN_FIRST_ROUND(), &token, &first_round_vote("a")).await;
        set_paused(&pool, false).await.unwrap();
        let resumed = vote(&pool, IN_FIRST_ROUND(), &token, &first_round_vote("a")).await;

        assert_eq!(paused.status, StatusCode::FORBIDDEN);
        assert_eq!(resumed.status, StatusCode::CREATED);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn an_invalid_round_is_a_bad_request(pool: PgPool) {
        candidates(&pool).await;
        let token = login(&pool).await;
        let body = json!({"round": 3, "candidateId": "a"});

        let answer = vote(&pool, IN_FIRST_ROUND(), &token, &body).await;

        assert_eq!(answer.status, StatusCode::BAD_REQUEST);
        assert_eq!(answer.body["error"], "invalid_round");
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn an_unknown_candidate_is_a_bad_request(pool: PgPool) {
        candidates(&pool).await;
        let token = login(&pool).await;

        let answer = vote(&pool, IN_FIRST_ROUND(), &token, &first_round_vote("nobody")).await;

        assert_eq!(answer.status, StatusCode::BAD_REQUEST);
        assert_eq!(answer.body["error"], "unknown_candidate");
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_candidate_outside_the_duel_is_a_bad_request(pool: PgPool) {
        candidates(&pool).await;
        let token = login(&pool).await;
        let body = json!({"round": 2, "candidateId": "a"});

        let answer = vote(&pool, paris(1, 12, 19), &token, &body).await;

        assert_eq!(answer.status, StatusCode::BAD_REQUEST);
        assert_eq!(answer.body["error"], "not_in_duel");
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn the_renew_option_reaches_the_vote(pool: PgPool) {
        candidates(&pool).await;
        let token = login(&pool).await;
        let body = json!({"round": 1, "candidateId": "a", "renew": true});

        vote(&pool, IN_FIRST_ROUND(), &token, &body).await;

        assert_eq!(
            renewal_of(&pool, &voter_key_of("12345")).await,
            Some((choice("a"), date(1, 19)))
        );
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn an_unticked_box_stops_the_renewal(pool: PgPool) {
        candidates(&pool).await;
        let token = login(&pool).await;
        let key = voter_key_of("12345");
        set_renewal(&pool, &key, &choice("a"), date(1, 15))
            .await
            .unwrap();
        let body = json!({"round": 1, "candidateId": "b", "renew": false});

        vote(&pool, IN_FIRST_ROUND(), &token, &body).await;

        assert_eq!(renewal_of(&pool, &key).await, None);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_ballot_without_the_box_leaves_the_renewal_alone(pool: PgPool) {
        candidates(&pool).await;
        let without_box = [
            json!({"round": 1, "candidateId": "b", "renew": null}),
            first_round_vote("b"),
        ];
        for (sub, body) in ["12345", "67890"].into_iter().zip(without_box) {
            let token = login_at(&pool, IN_FIRST_ROUND(), sub).await;
            let key = voter_key_of(sub);
            set_renewal(&pool, &key, &choice("a"), date(1, 15))
                .await
                .unwrap();

            let answer = vote(&pool, IN_FIRST_ROUND(), &token, &body).await;

            assert_eq!(answer.status, StatusCode::CREATED);
            assert_eq!(
                renewal_of(&pool, &key).await,
                Some((choice("a"), date(1, 15)))
            );
        }
    }

    async fn stored_choices(pool: &PgPool) -> Vec<Option<String>> {
        sqlx::query_scalar!("SELECT candidate_id FROM votes ORDER BY round, candidate_id")
            .fetch_all(pool)
            .await
            .unwrap()
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_blank_vote_is_created_in_the_first_round(pool: PgPool) {
        candidates(&pool).await;
        let token = login(&pool).await;
        let body = json!({"round": 1, "blank": true});

        let answer = vote(&pool, IN_FIRST_ROUND(), &token, &body).await;

        assert_eq!(answer.status, StatusCode::CREATED);
        assert_eq!(stored_choices(&pool).await, [None]);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_blank_vote_is_created_in_the_second_round(pool: PgPool) {
        candidates(&pool).await;
        let first = login_at(&pool, IN_FIRST_ROUND(), "1").await;
        let second = login_at(&pool, IN_FIRST_ROUND(), "2").await;
        vote(&pool, IN_FIRST_ROUND(), &first, &first_round_vote("a")).await;
        vote(&pool, IN_FIRST_ROUND(), &second, &first_round_vote("b")).await;
        close_round(
            &pool,
            &Closing {
                day: date(1, 12),
                round: Round::First,
                at: paris(1, 12, 18),
                duel: None::<&Duel>,
            },
        )
        .await
        .unwrap();
        let body = json!({"round": 2, "blank": true});

        let answer = vote(&pool, paris(1, 12, 19), &first, &body).await;

        assert_eq!(answer.status, StatusCode::CREATED);
        assert_eq!(
            stored_choices(&pool).await,
            [Some("a".to_owned()), Some("b".to_owned()), None]
        );
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_blank_vote_after_a_vote_is_a_conflict(pool: PgPool) {
        candidates(&pool).await;
        let token = login(&pool).await;

        vote(&pool, IN_FIRST_ROUND(), &token, &first_round_vote("a")).await;
        let answer = vote(
            &pool,
            IN_FIRST_ROUND(),
            &token,
            &json!({"round": 1, "blank": true}),
        )
        .await;

        assert_eq!(answer.status, StatusCode::CONFLICT);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_blank_vote_in_a_closed_round_is_forbidden(pool: PgPool) {
        candidates(&pool).await;
        let token = login(&pool).await;
        let body = json!({"round": 1, "blank": true});

        let answer = vote(&pool, paris(1, 12, 21), &token, &body).await;

        assert_eq!(answer.status, StatusCode::FORBIDDEN);
        assert_eq!(answer.body["error"], "round_closed");
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_vote_cannot_be_both_blank_and_for_a_candidate(pool: PgPool) {
        candidates(&pool).await;
        let token = login(&pool).await;
        let body = json!({"round": 1, "candidateId": "a", "blank": true});

        let answer = vote(&pool, IN_FIRST_ROUND(), &token, &body).await;

        assert_eq!(answer.status, StatusCode::BAD_REQUEST);
        assert_eq!(answer.body["error"], "unknown_candidate");
        assert_eq!(votes_in(&pool).await, 0);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_vote_needs_a_candidate_or_a_blank(pool: PgPool) {
        candidates(&pool).await;
        let token = login(&pool).await;

        for body in [
            json!({"round": 1}),
            json!({"round": 1, "blank": false}),
            json!({"round": 1, "candidateId": null, "renew": true}),
        ] {
            let answer = vote(&pool, IN_FIRST_ROUND(), &token, &body).await;

            assert_eq!(answer.status, StatusCode::BAD_REQUEST);
            assert_eq!(answer.body["error"], "unknown_candidate");
        }
        assert_eq!(votes_in(&pool).await, 0);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn an_explicit_false_blank_is_a_vote_for_the_candidate(pool: PgPool) {
        candidates(&pool).await;
        let token = login(&pool).await;
        let body = json!({"round": 1, "candidateId": "a", "blank": false});

        let answer = vote(&pool, IN_FIRST_ROUND(), &token, &body).await;

        assert_eq!(answer.status, StatusCode::CREATED);
        assert_eq!(stored_choices(&pool).await, [Some("a".to_owned())]);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn the_renew_option_reaches_a_blank_vote(pool: PgPool) {
        candidates(&pool).await;
        let token = login(&pool).await;
        let body = json!({"round": 1, "blank": true, "renew": true});

        vote(&pool, IN_FIRST_ROUND(), &token, &body).await;

        assert_eq!(
            renewal_of(&pool, &voter_key_of("12345")).await,
            Some((Choice::Blank, date(1, 19)))
        );
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn my_day_says_which_rounds_are_done_without_the_choice(pool: PgPool) {
        candidates(&pool).await;
        let token = login(&pool).await;
        vote(&pool, IN_FIRST_ROUND(), &token, &first_round_vote("a")).await;

        let answer = call(&pool, IN_FIRST_ROUND(), get("/v1/me/today", &token)).await;

        assert_eq!(answer.status, StatusCode::OK);
        assert_eq!(
            answer.body,
            json!({
                "votedRound1": true,
                "votedRound2": false,
                "renewing": false,
                "renewalEndsAt": null,
            })
        );
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn my_day_reports_the_second_round(pool: PgPool) {
        candidates(&pool).await;
        let first = login_at(&pool, IN_FIRST_ROUND(), "1").await;
        let second = login_at(&pool, IN_FIRST_ROUND(), "2").await;
        vote(&pool, IN_FIRST_ROUND(), &first, &first_round_vote("a")).await;
        vote(&pool, IN_FIRST_ROUND(), &second, &first_round_vote("b")).await;
        close_round(
            &pool,
            &Closing {
                day: date(1, 12),
                round: Round::First,
                at: paris(1, 12, 18),
                duel: None::<&Duel>,
            },
        )
        .await
        .unwrap();
        let body = json!({"round": 2, "candidateId": "a"});
        vote(&pool, paris(1, 12, 19), &first, &body).await;

        let answer = call(&pool, paris(1, 12, 19), get("/v1/me/today", &first)).await;

        assert_eq!(answer.body["votedRound2"], true);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn opening_the_app_leaves_the_renewal_alone(pool: PgPool) {
        candidates(&pool).await;
        let token = login(&pool).await;
        let key: VoterKey = voter_key_of("12345");
        set_renewal(&pool, &key, &choice("a"), date(1, 13))
            .await
            .unwrap();

        let answer = call(&pool, IN_FIRST_ROUND(), get("/v1/me/today", &token)).await;

        assert_eq!(answer.body["renewing"], true);
        assert_eq!(answer.body["renewalEndsAt"], "2027-01-13T19:00:00Z");
        assert_eq!(
            renewal_of(&pool, &key).await,
            Some((choice("a"), date(1, 13)))
        );
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_finished_renewal_is_no_longer_reported(pool: PgPool) {
        candidates(&pool).await;
        let token = login(&pool).await;
        let key: VoterKey = voter_key_of("12345");
        set_renewal(&pool, &key, &choice("a"), date(1, 11))
            .await
            .unwrap();

        let answer = call(&pool, IN_FIRST_ROUND(), get("/v1/me/today", &token)).await;

        assert_eq!(answer.body["renewing"], false);
        assert_eq!(answer.body["renewalEndsAt"], Value::Null);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_voter_can_stop_the_renewal(pool: PgPool) {
        candidates(&pool).await;
        let token = login(&pool).await;
        let key = voter_key_of("12345");
        set_renewal(&pool, &key, &choice("a"), date(1, 13))
            .await
            .unwrap();

        let answer = call(
            &pool,
            IN_FIRST_ROUND(),
            delete("/v1/me/reconduction", &token),
        )
        .await;

        assert_eq!(answer.status, StatusCode::NO_CONTENT);
        assert_eq!(renewal_of(&pool, &key).await, None);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_voter_can_erase_their_data(pool: PgPool) {
        candidates(&pool).await;
        let token = login(&pool).await;
        vote(&pool, IN_FIRST_ROUND(), &token, &first_round_vote("a")).await;

        let answer = call(&pool, IN_FIRST_ROUND(), delete("/v1/me", &token)).await;

        assert_eq!(answer.status, StatusCode::NO_CONTENT);
        assert_eq!(votes_in(&pool).await, 0);
    }

    fn challenge_from(address: &str) -> Request<Body> {
        Request::post("/v1/auth/challenge")
            .header("x-forwarded-for", address)
            .body(Body::empty())
            .unwrap()
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_flood_of_challenges_stops_at_the_limit(pool: PgPool) {
        let app = router(stand_at(&pool, IN_FIRST_ROUND()));
        for _ in 0..60 {
            let response = app.clone().oneshot(challenge_from("1.1.1.1")).await;
            assert_eq!(response.unwrap().status(), StatusCode::OK);
        }

        let refused = app
            .clone()
            .oneshot(challenge_from("1.1.1.1"))
            .await
            .unwrap();
        let other = app.oneshot(challenge_from("2.2.2.2")).await.unwrap();

        assert_eq!(refused.status(), StatusCode::TOO_MANY_REQUESTS);
        assert_eq!(other.status(), StatusCode::OK);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_refused_challenge_writes_nothing(pool: PgPool) {
        let app = router(stand_at(&pool, IN_FIRST_ROUND()));
        for _ in 0..61 {
            app.clone()
                .oneshot(challenge_from("1.1.1.1"))
                .await
                .unwrap();
        }

        let stored = sqlx::query_scalar!("SELECT count(*) AS \"count!\" FROM auth_challenges")
            .fetch_one(&pool)
            .await
            .unwrap();

        assert_eq!(stored, 60);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn sign_ins_share_the_limit_of_their_address(pool: PgPool) {
        let app = router(stand_at(&pool, IN_FIRST_ROUND()));
        for _ in 0..60 {
            app.clone()
                .oneshot(challenge_from("1.1.1.1"))
                .await
                .unwrap();
        }
        let body = login_body("unknown", "good:1", "good");
        let mut request = post("/v1/auth", None, &body);
        request
            .headers_mut()
            .insert("x-forwarded-for", "1.1.1.1".parse().unwrap());

        let refused = app.oneshot(request).await.unwrap();

        assert_eq!(refused.status(), StatusCode::TOO_MANY_REQUESTS);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_flood_of_votes_stops_at_two(pool: PgPool) {
        candidates(&pool).await;
        let token = login(&pool).await;
        let other = login_at(&pool, IN_FIRST_ROUND(), "2").await;
        let app = router(stand_at(&pool, IN_FIRST_ROUND()));
        let body = first_round_vote("a");
        for expected in [StatusCode::CREATED, StatusCode::CONFLICT] {
            let response = app.clone().oneshot(post("/v1/vote", Some(&token), &body));
            assert_eq!(response.await.unwrap().status(), expected);
        }

        let refused = app.clone().oneshot(post("/v1/vote", Some(&token), &body));
        let another = app.clone().oneshot(post("/v1/vote", Some(&other), &body));
        let reading = app.oneshot(get("/v1/me/today", &token));

        assert_eq!(
            refused.await.unwrap().status(),
            StatusCode::TOO_MANY_REQUESTS
        );
        assert_eq!(another.await.unwrap().status(), StatusCode::CREATED);
        assert_eq!(reading.await.unwrap().status(), StatusCode::OK);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_flood_from_one_voter_stops_at_the_limit(pool: PgPool) {
        let token = login(&pool).await;
        let other = login_at(&pool, IN_FIRST_ROUND(), "2").await;
        let app = router(stand_at(&pool, IN_FIRST_ROUND()));
        for _ in 0..10 {
            let response = app.clone().oneshot(get("/v1/me/today", &token)).await;
            assert_eq!(response.unwrap().status(), StatusCode::OK);
        }

        let refused = app
            .clone()
            .oneshot(get("/v1/me/today", &token))
            .await
            .unwrap();
        let another = app.oneshot(get("/v1/me/today", &other)).await.unwrap();

        assert_eq!(refused.status(), StatusCode::TOO_MANY_REQUESTS);
        assert_eq!(another.status(), StatusCode::OK);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_forged_session_is_not_counted_for_its_voter(pool: PgPool) {
        let token = login(&pool).await;
        let forged = format!("{token}x");
        let app = router(stand_at(&pool, IN_FIRST_ROUND()));
        for _ in 0..11 {
            app.clone()
                .oneshot(get("/v1/me/today", &forged))
                .await
                .unwrap();
        }

        let response = app.oneshot(get("/v1/me/today", &token)).await.unwrap();

        assert_eq!(response.status(), StatusCode::OK);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn an_erasure_only_touches_its_author(pool: PgPool) {
        candidates(&pool).await;
        let author = login_at(&pool, IN_FIRST_ROUND(), "1").await;
        let other = login_at(&pool, IN_FIRST_ROUND(), "2").await;
        vote(&pool, IN_FIRST_ROUND(), &author, &first_round_vote("a")).await;
        vote(&pool, IN_FIRST_ROUND(), &other, &first_round_vote("b")).await;

        call(&pool, IN_FIRST_ROUND(), delete("/v1/me", &author)).await;

        assert_eq!(votes_in(&pool).await, 1);
        let answer = call(&pool, IN_FIRST_ROUND(), get("/v1/me/today", &other)).await;
        assert_eq!(answer.body["votedRound1"], true);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_forged_session_erases_nothing(pool: PgPool) {
        candidates(&pool).await;
        let token = login(&pool).await;
        vote(&pool, IN_FIRST_ROUND(), &token, &first_round_vote("a")).await;
        let forged = format!("{token}x");

        let answer = call(&pool, IN_FIRST_ROUND(), delete("/v1/me", &forged)).await;

        assert_eq!(answer.status, StatusCode::UNAUTHORIZED);
        assert_eq!(votes_in(&pool).await, 1);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn an_erasure_leaves_the_published_totals(pool: PgPool) {
        candidates(&pool).await;
        let token = login(&pool).await;
        vote(&pool, IN_FIRST_ROUND(), &token, &first_round_vote("a")).await;
        close_round(
            &pool,
            &Closing {
                day: date(1, 12),
                round: Round::First,
                at: paris(1, 12, 18),
                duel: None::<&Duel>,
            },
        )
        .await
        .unwrap();

        call(&pool, paris(1, 12, 19), delete("/v1/me", &token)).await;

        assert_eq!(votes_in(&pool).await, 0);
        let totals = round_results(&pool, date(1, 12), Round::First)
            .await
            .unwrap();
        assert_eq!(totals.len(), 1);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn an_erased_voter_has_to_sign_in_again_to_vote(pool: PgPool) {
        candidates(&pool).await;
        let token = login(&pool).await;
        call(&pool, IN_FIRST_ROUND(), delete("/v1/me", &token)).await;

        let answer = vote(&pool, IN_FIRST_ROUND(), &token, &first_round_vote("a")).await;

        assert_eq!(answer.status, StatusCode::UNAUTHORIZED);
        assert_eq!(answer.body["error"], "unauthorized");
    }

    #[test]
    fn every_error_has_its_status_and_code() {
        for (error, status, code) in [
            (ApiError::Unauthorized, 401, "unauthorized"),
            (ApiError::InvalidChallenge, 401, "invalid_challenge"),
            (ApiError::InvalidToken, 401, "invalid_token"),
            (ApiError::InvalidProof, 401, "invalid_proof"),
            (ApiError::InvalidRound, 400, "invalid_round"),
            (ApiError::UnknownCandidate, 400, "unknown_candidate"),
            (ApiError::NotInDuel, 400, "not_in_duel"),
            (ApiError::RoundClosed, 403, "round_closed"),
            (ApiError::AlreadyVoted, 409, "already_voted"),
            (ApiError::TooManyRequests, 429, "too_many_requests"),
            (ApiError::Unavailable, 503, "unavailable"),
            (ApiError::Internal, 500, "internal"),
        ] {
            assert_eq!(
                error.answer(),
                (StatusCode::from_u16(status).unwrap(), code)
            );
            assert_eq!(error.into_response().status().as_u16(), status);
        }
    }

    #[test]
    fn failures_become_the_right_errors() {
        assert_eq!(
            ApiError::from(AuthFailure::InvalidToken),
            ApiError::InvalidToken
        );
        assert_eq!(
            ApiError::from(AuthFailure::InvalidProof),
            ApiError::InvalidProof
        );
        assert_eq!(
            ApiError::from(AuthFailure::Unavailable),
            ApiError::Unavailable
        );
        assert_eq!(
            ApiError::from(VoteError::Refused(Refusal::RoundClosed)),
            ApiError::RoundClosed
        );
        assert_eq!(
            ApiError::from(VoteError::Database(sqlx::Error::PoolClosed)),
            ApiError::Internal
        );
    }
}
