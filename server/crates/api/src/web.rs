//! What the voting page needs on top of the routes of the app: it lives on the
//! public domain, calls this server from there, and keeps its session in a
//! cookie that its own script cannot read.

use crate::auth::session::WEB_SESSION_HOURS;
use axum::http::{HeaderMap, HeaderValue, Method, header};
use std::time::Duration;
use tower_http::cors::CorsLayer;

/// The prefix makes the browser keep the cookie for this host alone, and only
/// over HTTPS.
const COOKIE: &str = "__Host-session";
/// How long a browser may skip asking again whether the page is let in.
const PREFLIGHT_AGE: Duration = Duration::from_hours(2);

/// Lets the voting page in, with its cookie, and no other website. The routes
/// only read JSON, so a browser always asks here before it sends anything.
pub fn voting_page_only(origin: HeaderValue) -> CorsLayer {
    CorsLayer::new()
        .allow_origin(origin)
        .allow_credentials(true)
        .allow_methods([Method::GET, Method::POST])
        .allow_headers([header::CONTENT_TYPE])
        .max_age(PREFLIGHT_AGE)
}

/// The header that hands a session to the browser.
pub(crate) fn session_cookie(token: &str) -> String {
    let seconds = WEB_SESSION_HOURS * 60 * 60;
    format!("{COOKIE}={token}; Max-Age={seconds}; Path=/; Secure; HttpOnly; SameSite=Strict")
}

/// The session that the browser sends back, if any.
pub(crate) fn session_token(headers: &HeaderMap) -> Option<&str> {
    headers
        .get_all(header::COOKIE)
        .iter()
        .filter_map(|value| value.to_str().ok())
        .flat_map(|cookies| cookies.split(';'))
        .filter_map(|cookie| cookie.trim().split_once('='))
        .find_map(|(name, value)| (name == COOKIE).then_some(value))
}

#[cfg(test)]
mod tests {
    use super::{session_cookie, session_token};
    use crate::{
        auth::{attestation_nonce, session::Channel},
        routes::router,
        state::AppState,
        testing::{
            FakeAttestation, WEB_ORIGIN, add_candidate, add_voter, app_state, choice, date, paris,
            renewal_of, voter_key_of, votes_in,
        },
    };
    use axum::{
        body::{Body, to_bytes},
        http::{
            HeaderMap, HeaderValue, Method, Request, StatusCode,
            header::{
                ACCESS_CONTROL_ALLOW_CREDENTIALS, ACCESS_CONTROL_ALLOW_HEADERS,
                ACCESS_CONTROL_ALLOW_METHODS, ACCESS_CONTROL_ALLOW_ORIGIN, ACCESS_CONTROL_MAX_AGE,
                ACCESS_CONTROL_REQUEST_HEADERS, ACCESS_CONTROL_REQUEST_METHOD, AUTHORIZATION,
                CONTENT_TYPE, COOKIE, ORIGIN, SET_COOKIE,
            },
            request::Builder,
        },
    };
    use data::{
        renewals::set_renewal,
        settings::set_web_open,
        web_days::{WebDay, recent_web_days},
    };
    use jiff::{SignedDuration, Timestamp};
    use serde_json::{Value, json};
    use sqlx::PgPool;
    use std::sync::Arc;
    use tower::ServiceExt;

    fn headers(cookies: &[&'static str]) -> HeaderMap {
        cookies
            .iter()
            .map(|cookie| (COOKIE, HeaderValue::from_static(cookie)))
            .collect()
    }

    #[test]
    fn the_cookie_stays_out_of_reach_for_forty_eight_hours() {
        assert_eq!(
            session_cookie("token"),
            "__Host-session=token; Max-Age=172800; Path=/; Secure; HttpOnly; SameSite=Strict"
        );
    }

    #[test]
    fn the_session_is_found_among_other_cookies() {
        for cookies in [
            &["__Host-session=token"][..],
            &["other=1; __Host-session=token; last=2"],
            &["other=1", "__Host-session=token"],
        ] {
            assert_eq!(session_token(&headers(cookies)), Some("token"));
        }
    }

    #[test]
    fn no_session_is_made_up() {
        for cookies in [
            &[][..],
            &["other=token"],
            &["__Host-session"],
            &["x__Host-session=token"],
        ] {
            assert_eq!(session_token(&headers(cookies)), None);
        }
    }

    const NOW: fn() -> Timestamp = || paris(1, 12, 10);

    struct Answer {
        status: StatusCode,
        headers: HeaderMap,
        body: String,
    }

    impl Answer {
        fn error(&self) -> Value {
            serde_json::from_str::<Value>(&self.body).unwrap()["error"].clone()
        }

        /// What a browser would send back after this answer.
        fn cookie(&self) -> String {
            let cookie = self.headers[SET_COOKIE].to_str().unwrap();
            cookie.split(';').next().unwrap().to_owned()
        }
    }

    async fn send(state: AppState, request: Request<Body>) -> Answer {
        let response = router(state).oneshot(request).await.unwrap();
        let (status, headers) = (response.status(), response.headers().clone());
        let bytes = to_bytes(response.into_body(), 1024 * 1024).await.unwrap();
        Answer {
            status,
            headers,
            body: String::from_utf8(bytes.to_vec()).unwrap(),
        }
    }

    fn json_body(request: Builder, body: &Value) -> Request<Body> {
        request
            .header(CONTENT_TYPE, "application/json")
            .body(Body::from(body.to_string()))
            .unwrap()
    }

    async fn open(pool: &PgPool) {
        add_candidate(pool, "a").await;
        add_candidate(pool, "b").await;
        set_web_open(pool, true).await.unwrap();
    }

    async fn challenge(pool: &PgPool) -> String {
        let request = Request::post("/v1/auth/challenge")
            .body(Body::empty())
            .unwrap();
        let answer = send(app_state(pool, NOW()), request).await;
        let body: Value = serde_json::from_str(&answer.body).unwrap();
        body["challenge"].as_str().unwrap().to_owned()
    }

    fn login_body(challenge: &str, id_token: &str, ticket: &str) -> Value {
        json!({
            "provider": "google",
            "idToken": id_token,
            "challenge": challenge,
            "proof": {"platform": "web", "turnstile": ticket},
        })
    }

    async fn login_with(pool: &PgPool, body: &Value) -> Answer {
        let request = json_body(Request::post("/v1/auth"), body);
        send(app_state(pool, NOW()), request).await
    }

    async fn login(pool: &PgPool) -> Answer {
        let challenge = challenge(pool).await;
        let token = format!("good:12345#{challenge}");
        login_with(pool, &login_body(&challenge, &token, "good")).await
    }

    async fn vote_at(pool: &PgPool, now: Timestamp, cookie: &str, body: &Value) -> Answer {
        let request = json_body(Request::post("/v1/vote").header(COOKIE, cookie), body);
        send(app_state(pool, now), request).await
    }

    fn vote_for(candidate: &str) -> Value {
        json!({"round": 1, "candidateId": candidate})
    }

    async fn days(pool: &PgPool) -> Vec<WebDay> {
        recent_web_days(pool).await.unwrap()
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_sign_in_gives_the_session_in_a_cookie_alone(pool: PgPool) {
        open(&pool).await;

        let answer = login(&pool).await;

        assert_eq!(answer.status, StatusCode::NO_CONTENT);
        assert_eq!(answer.body, "");
        let token = answer.cookie().replace("__Host-session=", "");
        assert_eq!(
            answer.headers[SET_COOKIE].to_str().unwrap(),
            session_cookie(&token)
        );
        let session = app_state(&pool, NOW())
            .sessions
            .verify(&token, NOW())
            .unwrap();
        assert_eq!(session.voter, voter_key_of("12345"));
        assert_eq!(session.channel, Channel::Web);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn the_ticket_is_tied_to_the_challenge_and_the_token(pool: PgPool) {
        open(&pool).await;
        let challenge = challenge(&pool).await;
        let token = format!("good:12345#{challenge}");
        let attestation = FakeAttestation::default();
        let seen = attestation.seen_nonce.clone();
        let mut state = app_state(&pool, NOW());
        state.attestation = Arc::new(attestation);

        send(
            state,
            json_body(
                Request::post("/v1/auth"),
                &login_body(&challenge, &token, "good"),
            ),
        )
        .await;

        assert_eq!(
            seen.lock().await.clone(),
            Some(attestation_nonce(&challenge, &token))
        );
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_bad_token_or_a_bad_ticket_opens_nothing(pool: PgPool) {
        open(&pool).await;
        for (token, ticket, error) in [
            ("good:12345#another", "good", "invalid_token"),
            ("good:12345", "good", "invalid_token"),
            ("good:12345#challenge", "bad", "invalid_proof"),
        ] {
            let challenge = challenge(&pool).await;
            let token = token.replace("#challenge", &format!("#{challenge}"));

            let answer = login_with(&pool, &login_body(&challenge, &token, ticket)).await;

            assert_eq!(answer.status, StatusCode::UNAUTHORIZED);
            assert_eq!(answer.error(), error);
            assert!(!answer.headers.contains_key(SET_COOKIE));
        }
        assert_eq!(days(&pool).await, []);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn the_same_account_votes_once_on_the_web_and_in_the_app(pool: PgPool) {
        open(&pool).await;
        let cookie = login(&pool).await.cookie();
        let state = app_state(&pool, NOW());
        let app = state
            .sessions
            .issue(&voter_key_of("12345"), Channel::App, NOW())
            .unwrap();

        let web = vote_at(&pool, NOW(), &cookie, &vote_for("a")).await;
        let phone = send(
            state,
            json_body(
                Request::post("/v1/vote").header(AUTHORIZATION, format!("Bearer {app}")),
                &vote_for("b"),
            ),
        )
        .await;

        assert_eq!(web.status, StatusCode::CREATED);
        assert_eq!(phone.status, StatusCode::CONFLICT);
        assert_eq!(votes_in(&pool).await, 1);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn the_page_knows_what_is_left_to_do(pool: PgPool) {
        open(&pool).await;
        let cookie = login(&pool).await.cookie();
        vote_at(&pool, NOW(), &cookie, &vote_for("a")).await;

        let request = Request::get("/v1/me/today")
            .header(COOKIE, cookie)
            .body(Body::empty())
            .unwrap();
        let answer = send(app_state(&pool, NOW()), request).await;

        assert_eq!(answer.status, StatusCode::OK);
        let day: Value = serde_json::from_str(&answer.body).unwrap();
        assert_eq!(day["votedRound1"], true);
        assert_eq!(day["votedRound2"], false);
    }

    /// What the page asks as it opens, before anybody signs in.
    async fn first_question(pool: &PgPool) -> Answer {
        let request = Request::get("/v1/me/today").body(Body::empty()).unwrap();
        send(app_state(pool, NOW()), request).await
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn the_page_learns_at_once_whether_the_website_is_open(pool: PgPool) {
        let closed = first_question(&pool).await;
        set_web_open(&pool, true).await.unwrap();
        let open = first_question(&pool).await;

        assert_eq!(closed.status, StatusCode::FORBIDDEN);
        assert_eq!(closed.error(), "web_closed");
        assert_eq!(open.status, StatusCode::UNAUTHORIZED);
        assert_eq!(open.error(), "unauthorized");
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_web_session_ends_after_forty_eight_hours(pool: PgPool) {
        open(&pool).await;
        let cookie = login(&pool).await.cookie();
        let end = NOW() + SignedDuration::from_hours(48);

        let late = vote_at(&pool, end, &cookie, &vote_for("a")).await;
        let in_time = vote_at(
            &pool,
            end - SignedDuration::from_secs(1),
            &cookie,
            &vote_for("a"),
        )
        .await;

        assert_eq!(late.status, StatusCode::UNAUTHORIZED);
        assert_eq!(in_time.status, StatusCode::CREATED);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_session_only_opens_by_its_own_way(pool: PgPool) {
        open(&pool).await;
        let voter = add_voter(&pool, 'a').await;
        let issue = |channel| {
            app_state(&pool, NOW())
                .sessions
                .issue(&voter, channel, NOW())
                .unwrap()
        };
        let in_header = format!("Bearer {}", issue(Channel::Web));
        let in_cookie = format!("__Host-session={}", issue(Channel::App));

        for request in [
            Request::post("/v1/vote").header(AUTHORIZATION, in_header),
            Request::post("/v1/vote").header(COOKIE, in_cookie),
        ] {
            let answer = send(app_state(&pool, NOW()), json_body(request, &vote_for("a"))).await;

            assert_eq!(answer.status, StatusCode::UNAUTHORIZED);
        }
        assert_eq!(votes_in(&pool).await, 0);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_web_session_neither_erases_nor_stops_anything(pool: PgPool) {
        open(&pool).await;
        let answer = login(&pool).await;
        let cookie = answer.cookie();
        let bearer = cookie.replace("__Host-session=", "Bearer ");

        for path in ["/v1/me", "/v1/me/reconduction"] {
            for (name, value) in [(COOKIE, &cookie), (AUTHORIZATION, &bearer)] {
                let request = Request::delete(path)
                    .header(name, value)
                    .body(Body::empty())
                    .unwrap();

                let answer = send(app_state(&pool, NOW()), request).await;

                assert_eq!(answer.status, StatusCode::UNAUTHORIZED);
            }
        }
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_web_vote_never_touches_the_renewal(pool: PgPool) {
        open(&pool).await;
        let cookie = login(&pool).await.cookie();
        let voter = voter_key_of("12345");

        let body = json!({"round": 1, "candidateId": "a", "renew": true});
        vote_at(&pool, NOW(), &cookie, &body).await;
        assert_eq!(renewal_of(&pool, &voter).await, None);

        set_renewal(&pool, &voter, &choice("a"), date(1, 15))
            .await
            .unwrap();
        let next_day = NOW() + SignedDuration::from_hours(24);
        let answer = vote_at(&pool, next_day, &cookie, &vote_for("b")).await;

        assert_eq!(answer.status, StatusCode::CREATED);
        assert_eq!(
            renewal_of(&pool, &voter).await,
            Some((choice("a"), date(1, 15)))
        );
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_closed_website_refuses_sign_ins_and_votes(pool: PgPool) {
        open(&pool).await;
        let cookie = login(&pool).await.cookie();
        set_web_open(&pool, false).await.unwrap();

        for answer in [
            login(&pool).await,
            vote_at(&pool, NOW(), &cookie, &vote_for("a")).await,
        ] {
            assert_eq!(answer.status, StatusCode::FORBIDDEN);
            assert_eq!(answer.error(), "web_closed");
        }
        assert_eq!(votes_in(&pool).await, 0);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_closed_website_leaves_the_app_alone(pool: PgPool) {
        add_candidate(&pool, "a").await;
        let challenge = challenge(&pool).await;
        let mut body = login_body(&challenge, "good:12345", "");
        body["proof"] = json!({"platform": "android", "token": "good"});

        let signed_in = login_with(&pool, &body).await;
        let token = serde_json::from_str::<Value>(&signed_in.body).unwrap()["token"].clone();
        let bearer = format!("Bearer {}", token.as_str().unwrap());
        let voted = send(
            app_state(&pool, NOW()),
            json_body(
                Request::post("/v1/vote").header(AUTHORIZATION, bearer),
                &vote_for("a"),
            ),
        )
        .await;

        assert_eq!(signed_in.status, StatusCode::OK);
        assert!(!signed_in.headers.contains_key(SET_COOKIE));
        assert_eq!(voted.status, StatusCode::CREATED);
        assert_eq!(days(&pool).await, []);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn only_what_happened_is_counted(pool: PgPool) {
        open(&pool).await;
        let cookie = login(&pool).await.cookie();

        vote_at(&pool, NOW(), &cookie, &vote_for("a")).await;
        let again = vote_at(&pool, NOW(), &cookie, &vote_for("a")).await;

        assert_eq!(again.status, StatusCode::CONFLICT);
        assert_eq!(
            days(&pool).await,
            [WebDay {
                day: date(1, 12),
                sign_ins: 1,
                first_round_votes: 1,
                second_round_votes: 0,
            }]
        );
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_broken_total_never_hides_a_stored_vote(pool: PgPool) {
        open(&pool).await;
        let cookie = login(&pool).await.cookie();
        sqlx::query!("DROP TABLE web_days")
            .execute(&pool)
            .await
            .unwrap();

        let answer = vote_at(&pool, NOW(), &cookie, &vote_for("a")).await;

        assert_eq!(answer.status, StatusCode::CREATED);
        assert_eq!(votes_in(&pool).await, 1);
    }

    async fn preflight(pool: &PgPool, path: &str) -> Answer {
        let request = Request::builder()
            .method(Method::OPTIONS)
            .uri(path)
            .header(ORIGIN, "https://elsewhere.example")
            .header(ACCESS_CONTROL_REQUEST_METHOD, "POST")
            .header(ACCESS_CONTROL_REQUEST_HEADERS, "content-type")
            .body(Body::empty())
            .unwrap();
        send(app_state(pool, NOW()), request).await
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn browsers_learn_that_only_the_voting_page_is_let_in(pool: PgPool) {
        for path in ["/v1/auth/challenge", "/v1/auth", "/v1/vote", "/v1/me/today"] {
            let answer = preflight(&pool, path).await;

            assert_eq!(answer.status, StatusCode::OK, "{path}");
            for (name, value) in [
                (ACCESS_CONTROL_ALLOW_ORIGIN, WEB_ORIGIN),
                (ACCESS_CONTROL_ALLOW_CREDENTIALS, "true"),
                (ACCESS_CONTROL_ALLOW_METHODS, "GET,POST"),
                (ACCESS_CONTROL_ALLOW_HEADERS, "content-type"),
                (ACCESS_CONTROL_MAX_AGE, "7200"),
            ] {
                assert_eq!(answer.headers[&name], value, "{path} {name}");
            }
        }
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn the_other_routes_let_no_page_in(pool: PgPool) {
        for path in [
            "/v1/me",
            "/v1/me/reconduction",
            "/v1/erasure",
            "/health",
            "/suppression",
        ] {
            let answer = preflight(&pool, path).await;

            assert!(
                !answer.headers.contains_key(ACCESS_CONTROL_ALLOW_ORIGIN),
                "{path}"
            );
        }
    }
}
