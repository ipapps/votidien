//! The proof of a web sign-in. A browser has no device to attest, so
//! Cloudflare Turnstile says whether a person seems to be behind it.

use super::AuthFailure;
use crate::config::HiddenText;
use serde::{Deserialize, Serialize};

pub const SITEVERIFY_URL: &str = "https://challenges.cloudflare.com/turnstile/v0/siteverify";
/// What the voting page names its widget. A ticket drawn for anything else is
/// refused.
const ACTION: &str = "connexion";
/// Answers that say nothing about the ticket: Cloudflare failed, or the secret
/// of this server is wrong.
const SERVICE_FAULTS: [&str; 3] = [
    "internal-error",
    "invalid-input-secret",
    "missing-input-secret",
];

#[derive(Debug, Serialize)]
struct Question<'a> {
    secret: &'a str,
    response: &'a str,
}

#[derive(Debug, Deserialize)]
struct Verdict {
    success: bool,
    #[serde(default)]
    hostname: Option<String>,
    #[serde(default)]
    action: Option<String>,
    #[serde(default)]
    cdata: Option<String>,
    #[serde(default, rename = "error-codes")]
    errors: Vec<String>,
}

/// Checks Turnstile tickets through Cloudflare. The address of the visitor is
/// never sent: Cloudflare does not need it.
pub struct Turnstile {
    client: reqwest::Client,
    secret: HiddenText,
    hostname: String,
    url: String,
}

impl Turnstile {
    #[must_use]
    pub const fn new(
        client: reqwest::Client,
        secret: HiddenText,
        hostname: String,
        url: String,
    ) -> Self {
        Self {
            client,
            secret,
            hostname,
            url,
        }
    }

    /// Checks one ticket, which must have been drawn on the voting page for
    /// this very sign-in.
    ///
    /// # Errors
    ///
    /// Returns `InvalidProof` for a refused ticket, and `Unavailable` if
    /// Cloudflare cannot answer.
    pub async fn verify(&self, ticket: &str, nonce: &str) -> Result<(), AuthFailure> {
        let answer = self
            .client
            .post(&self.url)
            .json(&Question {
                secret: self.secret.as_str(),
                response: ticket,
            })
            .send()
            .await
            .map_err(|_| AuthFailure::Unavailable)?;
        let verdict: Verdict = answer.json().await.map_err(|_| AuthFailure::Unavailable)?;

        if verdict
            .errors
            .iter()
            .any(|error| SERVICE_FAULTS.contains(&error.as_str()))
        {
            return Err(AuthFailure::Unavailable);
        }
        if verdict.success
            && verdict.hostname.as_deref() == Some(self.hostname.as_str())
            && verdict.action.as_deref() == Some(ACTION)
            && verdict.cdata.as_deref() == Some(nonce)
        {
            Ok(())
        } else {
            Err(AuthFailure::InvalidProof)
        }
    }
}

#[cfg(test)]
mod tests {
    use super::{SITEVERIFY_URL, Turnstile};
    use crate::{auth::AuthFailure, config::HiddenText, testing::fake_http};
    use serde_json::{Value, json};

    fn turnstile(url: &str) -> Turnstile {
        Turnstile::new(
            reqwest::Client::new(),
            HiddenText::new("turnstile-secret".to_owned()),
            "votidien.example".to_owned(),
            url.to_owned(),
        )
    }

    fn accepted() -> Value {
        json!({
            "success": true,
            "hostname": "votidien.example",
            "action": "connexion",
            "cdata": "nonce",
            "error-codes": [],
        })
    }

    async fn verdict_on(status: u16, answer: Value) -> Result<(), AuthFailure> {
        let server = fake_http(status, answer).await;
        turnstile(&server.url).verify("ticket", "nonce").await
    }

    #[test]
    fn cloudflare_is_asked_over_https() {
        assert_eq!(
            SITEVERIFY_URL,
            "https://challenges.cloudflare.com/turnstile/v0/siteverify"
        );
    }

    #[tokio::test]
    async fn a_ticket_of_this_sign_in_is_accepted() {
        assert_eq!(verdict_on(200, accepted()).await, Ok(()));
    }

    #[tokio::test]
    async fn cloudflare_receives_the_secret_and_the_ticket_alone() {
        let server = fake_http(200, accepted()).await;

        turnstile(&server.url)
            .verify("ticket", "nonce")
            .await
            .unwrap();

        let body: Value = serde_json::from_str(&server.last_request().await.body).unwrap();
        assert_eq!(
            body,
            json!({"secret": "turnstile-secret", "response": "ticket"})
        );
    }

    #[tokio::test]
    async fn a_ticket_drawn_elsewhere_is_refused() {
        for (field, value) in [
            ("success", json!(false)),
            ("hostname", json!("example.com")),
            ("action", json!("autre")),
            ("cdata", json!("another-sign-in")),
            ("hostname", Value::Null),
            ("action", Value::Null),
            ("cdata", Value::Null),
        ] {
            let mut answer = accepted();
            answer[field] = value;

            assert_eq!(
                verdict_on(200, answer).await,
                Err(AuthFailure::InvalidProof),
                "{field}"
            );
        }
    }

    #[tokio::test]
    async fn a_refusal_with_few_details_is_still_a_refusal() {
        let spent = json!({"success": false, "error-codes": ["timeout-or-duplicate"]});

        assert_eq!(verdict_on(200, spent).await, Err(AuthFailure::InvalidProof));
    }

    #[tokio::test]
    async fn a_fault_of_the_service_is_not_blamed_on_the_visitor() {
        for error in [
            "internal-error",
            "invalid-input-secret",
            "missing-input-secret",
        ] {
            let fault = json!({"success": false, "error-codes": [error]});

            assert_eq!(
                verdict_on(400, fault).await,
                Err(AuthFailure::Unavailable),
                "{error}"
            );
        }
    }

    #[tokio::test]
    async fn an_unreadable_answer_means_unavailable() {
        assert_eq!(
            verdict_on(502, json!("bad gateway")).await,
            Err(AuthFailure::Unavailable)
        );
    }

    #[tokio::test]
    async fn an_unreachable_service_means_unavailable() {
        let verdict = turnstile("http://127.0.0.1:1/")
            .verify("ticket", "nonce")
            .await;

        assert_eq!(verdict, Err(AuthFailure::Unavailable));
    }
}
