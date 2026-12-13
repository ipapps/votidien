//! The deletion page that Google Play requires, outside the app. Someone who
//! no longer has the app, or who votes on the website, signs in with Apple or
//! Google and erases their votes.

use crate::{
    routes::{ApiError, ProviderBody, SignInSlot},
    state::AppState,
};
use axum::{
    Json,
    extract::State,
    http::{
        StatusCode,
        header::{
            CACHE_CONTROL, CONTENT_SECURITY_POLICY, CONTENT_TYPE, REFERRER_POLICY,
            X_CONTENT_TYPE_OPTIONS,
        },
    },
    response::{IntoResponse, Response},
};
use data::{challenges::consume_challenge, votes::delete_voter};
use domain::identity::{Provider, derive_voter_key};
use serde::Deserialize;

const PAGE: &str = include_str!("page.html");
const STYLE: &str = include_str!("page.css");
const SCRIPT: &str = include_str!("page.js");
/// Replaced by the client IDs, which the configuration keeps to safe characters.
const GOOGLE_SLOT: &str = "{{GOOGLE_WEB_CLIENT_ID}}";
const APPLE_SLOT: &str = "{{APPLE_WEB_CLIENT_ID}}";

/// Only this server and the two sign-ins: no other script, font or frame.
/// The button of Google sets inline styles and an inline logo, which never run
/// code.
const POLICY: &str = "default-src 'none'; \
    script-src 'self' https://accounts.google.com/gsi/client \
    https://appleid.cdn-apple.com; \
    style-src 'self' 'unsafe-inline' https://accounts.google.com/gsi/style; \
    frame-src https://accounts.google.com/gsi/; \
    connect-src 'self' https://accounts.google.com/gsi/; \
    img-src 'self' data:; base-uri 'none'; form-action 'none'; frame-ancestors 'none'";

pub(crate) async fn page(State(state): State<AppState>) -> Response {
    let html = PAGE
        .replace(GOOGLE_SLOT, &state.web_clients.google)
        .replace(APPLE_SLOT, &state.web_clients.apple);
    (
        [
            (CONTENT_TYPE, "text/html; charset=utf-8"),
            (CONTENT_SECURITY_POLICY, POLICY),
            (REFERRER_POLICY, "no-referrer"),
            (X_CONTENT_TYPE_OPTIONS, "nosniff"),
            (CACHE_CONTROL, "no-store"),
        ],
        html,
    )
        .into_response()
}

pub(crate) async fn style() -> Response {
    asset("text/css; charset=utf-8", STYLE)
}

pub(crate) async fn script() -> Response {
    asset("text/javascript; charset=utf-8", SCRIPT)
}

fn asset(content_type: &'static str, content: &'static str) -> Response {
    (
        [
            (CONTENT_TYPE, content_type),
            (X_CONTENT_TYPE_OPTIONS, "nosniff"),
        ],
        content,
    )
        .into_response()
}

#[derive(Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
pub(crate) struct ErasureBody {
    provider: ProviderBody,
    id_token: String,
    challenge: String,
}

/// Checks the challenge, then the account and the challenge that its token
/// carries, then erases the voter and their votes. Neither a session nor a
/// device proof is needed: only the owner of the account can ask, and only
/// once per challenge. The answer is the same whether votes existed or not.
pub(crate) async fn erase_from_web(
    State(state): State<AppState>,
    _: SignInSlot,
    Json(body): Json<ErasureBody>,
) -> Result<StatusCode, ApiError> {
    if !consume_challenge(&state.pool, &body.challenge, state.clock.now()).await? {
        return Err(ApiError::InvalidChallenge);
    }
    let provider = Provider::from(body.provider);
    let subject = state
        .id_tokens
        .web_subject(provider, &body.id_token, &body.challenge)
        .await?;
    let voter =
        derive_voter_key(&state.voter_secret, provider, &subject).ok_or(ApiError::Internal)?;
    delete_voter(&state.pool, &voter).await?;
    Ok(StatusCode::NO_CONTENT)
}

#[cfg(test)]
mod tests {
    use crate::{
        routes::router,
        testing::{add_candidate, paris, stand_at, voter_key_of, votes_in},
    };
    use axum::{
        body::{Body, to_bytes},
        http::{HeaderMap, Request, StatusCode},
    };
    use jiff::Timestamp;
    use serde_json::{Value, json};
    use sqlx::PgPool;
    use tower::ServiceExt;

    const NOW: fn() -> Timestamp = || paris(1, 12, 10);

    struct Answer {
        status: StatusCode,
        headers: HeaderMap,
        text: String,
    }

    impl Answer {
        fn json(&self) -> Value {
            serde_json::from_str(&self.text).unwrap_or(Value::Null)
        }

        fn header(&self, name: &str) -> &str {
            self.headers.get(name).unwrap().to_str().unwrap()
        }
    }

    async fn call(pool: &PgPool, request: Request<Body>) -> Answer {
        let response = router(stand_at(pool, NOW()))
            .oneshot(request)
            .await
            .unwrap();
        let status = response.status();
        let headers = response.headers().clone();
        let bytes = to_bytes(response.into_body(), 1024 * 1024).await.unwrap();
        Answer {
            status,
            headers,
            text: String::from_utf8(bytes.to_vec()).unwrap(),
        }
    }

    fn post(path: &str, token: Option<&str>, body: &Value) -> Request<Body> {
        let mut request = Request::post(path).header("content-type", "application/json");
        if let Some(token) = token {
            request = request.header("authorization", format!("Bearer {token}"));
        }
        request.body(Body::from(body.to_string())).unwrap()
    }

    async fn challenge(pool: &PgPool) -> String {
        let request = Request::post("/v1/auth/challenge")
            .body(Body::empty())
            .unwrap();
        call(pool, request).await.json()["challenge"]
            .as_str()
            .unwrap()
            .to_owned()
    }

    /// Signs in from the app and votes for `a`.
    async fn voter_who_voted(pool: &PgPool, sub: &str) {
        let challenge = challenge(pool).await;
        let login = json!({
            "provider": "google",
            "idToken": format!("good:{sub}"),
            "challenge": challenge,
            "proof": {"platform": "android", "token": "good"},
        });
        let session = call(pool, post("/v1/auth", None, &login)).await.json()["token"]
            .as_str()
            .unwrap()
            .to_owned();
        let vote = json!({"round": 1, "candidateId": "a"});
        let answer = call(pool, post("/v1/vote", Some(&session), &vote)).await;
        assert_eq!(answer.status, StatusCode::CREATED);
    }

    async fn erase(pool: &PgPool, id_token: &str, challenge: &str) -> Answer {
        let body = json!({"provider": "google", "idToken": id_token, "challenge": challenge});
        call(pool, post("/v1/erasure", None, &body)).await
    }

    async fn voter_exists(pool: &PgPool, sub: &str) -> bool {
        let key = voter_key_of(sub);
        sqlx::query_scalar!(
            "SELECT EXISTS (SELECT 1 FROM voters WHERE voter_key = $1) AS \"exists!\"",
            key.as_str()
        )
        .fetch_one(pool)
        .await
        .unwrap()
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn the_page_names_the_app_and_its_two_clients(pool: PgPool) {
        let request = Request::get("/suppression").body(Body::empty()).unwrap();

        let answer = call(&pool, request).await;

        assert_eq!(answer.status, StatusCode::OK);
        assert_eq!(answer.header("content-type"), "text/html; charset=utf-8");
        assert!(answer.text.contains("data-google=\"google-page\""));
        assert!(answer.text.contains("data-apple=\"apple-page\""));
        assert!(!answer.text.contains("{{"));
        assert!(answer.text.contains("Votidien"));
        assert!(answer.text.contains("/suppression.js"));
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn the_page_only_trusts_itself_and_the_two_sign_ins(pool: PgPool) {
        let request = Request::get("/suppression").body(Body::empty()).unwrap();

        let answer = call(&pool, request).await;

        let policy = answer.header("content-security-policy");
        assert!(policy.starts_with("default-src 'none';"));
        assert!(policy.contains(
            "script-src 'self' https://accounts.google.com/gsi/client \
             https://appleid.cdn-apple.com;"
        ));
        assert!(policy.contains("frame-ancestors 'none'"));
        assert_eq!(answer.header("referrer-policy"), "no-referrer");
        assert_eq!(answer.header("x-content-type-options"), "nosniff");
        assert_eq!(answer.header("cache-control"), "no-store");
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn the_page_files_have_their_types(pool: PgPool) {
        for (path, content_type, sample) in [
            ("/suppression.css", "text/css; charset=utf-8", "body"),
            (
                "/suppression.js",
                "text/javascript; charset=utf-8",
                "/v1/erasure",
            ),
        ] {
            let request = Request::get(path).body(Body::empty()).unwrap();

            let answer = call(&pool, request).await;

            assert_eq!(answer.status, StatusCode::OK, "{path}");
            assert_eq!(answer.header("content-type"), content_type, "{path}");
            assert_eq!(answer.header("x-content-type-options"), "nosniff");
            assert!(answer.text.contains(sample), "{path}");
        }
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn the_owner_of_an_account_erases_its_votes(pool: PgPool) {
        add_candidate(&pool, "a").await;
        voter_who_voted(&pool, "12345").await;
        let challenge = challenge(&pool).await;

        let answer = erase(&pool, &format!("good:12345#{challenge}"), &challenge).await;

        assert_eq!(answer.status, StatusCode::NO_CONTENT);
        assert_eq!(votes_in(&pool).await, 0);
        assert!(!voter_exists(&pool, "12345").await);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn only_the_account_of_the_token_is_erased(pool: PgPool) {
        add_candidate(&pool, "a").await;
        voter_who_voted(&pool, "1").await;
        voter_who_voted(&pool, "2").await;
        let challenge = challenge(&pool).await;

        erase(&pool, &format!("good:1#{challenge}"), &challenge).await;

        assert_eq!(votes_in(&pool).await, 1);
        assert!(voter_exists(&pool, "2").await);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn an_account_without_votes_gets_the_same_answer(pool: PgPool) {
        let challenge = challenge(&pool).await;

        let answer = erase(&pool, &format!("good:nobody#{challenge}"), &challenge).await;

        assert_eq!(answer.status, StatusCode::NO_CONTENT);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_challenge_serves_only_once(pool: PgPool) {
        add_candidate(&pool, "a").await;
        let challenge = challenge(&pool).await;
        erase(&pool, &format!("good:1#{challenge}"), &challenge).await;
        voter_who_voted(&pool, "1").await;

        let answer = erase(&pool, &format!("good:1#{challenge}"), &challenge).await;

        assert_eq!(answer.status, StatusCode::UNAUTHORIZED);
        assert_eq!(answer.json()["error"], "invalid_challenge");
        assert_eq!(votes_in(&pool).await, 1);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn an_unknown_challenge_erases_nothing(pool: PgPool) {
        add_candidate(&pool, "a").await;
        voter_who_voted(&pool, "1").await;

        let answer = erase(&pool, "good:1#made-up", "made-up").await;

        assert_eq!(answer.json()["error"], "invalid_challenge");
        assert_eq!(votes_in(&pool).await, 1);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_token_asked_for_another_challenge_erases_nothing(pool: PgPool) {
        add_candidate(&pool, "a").await;
        voter_who_voted(&pool, "1").await;
        let first = challenge(&pool).await;
        let second = challenge(&pool).await;

        let answer = erase(&pool, &format!("good:1#{first}"), &second).await;

        assert_eq!(answer.status, StatusCode::UNAUTHORIZED);
        assert_eq!(answer.json()["error"], "invalid_token");
        assert_eq!(votes_in(&pool).await, 1);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_wrong_token_erases_nothing(pool: PgPool) {
        add_candidate(&pool, "a").await;
        voter_who_voted(&pool, "1").await;
        let challenge = challenge(&pool).await;

        let answer = erase(&pool, &format!("bad#{challenge}"), &challenge).await;

        assert_eq!(answer.json()["error"], "invalid_token");
        assert_eq!(votes_in(&pool).await, 1);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn google_out_of_reach_makes_the_service_unavailable(pool: PgPool) {
        let challenge = challenge(&pool).await;

        let answer = erase(&pool, &format!("down#{challenge}"), &challenge).await;

        assert_eq!(answer.status, StatusCode::SERVICE_UNAVAILABLE);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn an_erasure_counts_as_a_sign_in_of_its_address(pool: PgPool) {
        let app = router(stand_at(&pool, NOW()));
        for _ in 0..60 {
            let request = Request::post("/v1/auth/challenge")
                .header("x-forwarded-for", "1.1.1.1")
                .body(Body::empty())
                .unwrap();
            app.clone().oneshot(request).await.unwrap();
        }
        let body = json!({"provider": "google", "idToken": "good:1#c", "challenge": "c"});
        let mut request = post("/v1/erasure", None, &body);
        request
            .headers_mut()
            .insert("x-forwarded-for", "1.1.1.1".parse().unwrap());

        let refused = app.oneshot(request).await.unwrap();

        assert_eq!(refused.status(), StatusCode::TOO_MANY_REQUESTS);
    }
}
