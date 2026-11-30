use super::AuthFailure;
use jiff::{SignedDuration, Timestamp};
use jsonwebtoken::{Algorithm, EncodingKey, Header, encode};
use serde::{Deserialize, Serialize};
use serde_json::json;
use tokio::sync::Mutex;

const SCOPE: &str = "https://www.googleapis.com/auth/playintegrity";
const GRANT_TYPE: &str = "urn:ietf:params:oauth:grant-type:jwt-bearer";
/// An access token is renewed this long before it expires.
const EXPIRY_MARGIN_SECONDS: i64 = 60;

const RECOGNIZED_APP: &str = "PLAY_RECOGNIZED";
const GENUINE_DEVICE: &str = "MEETS_DEVICE_INTEGRITY";

/// Where Google's services are, replaced in tests.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PlayEndpoints {
    pub token_url: String,
    pub decode_url: String,
}

impl PlayEndpoints {
    #[must_use]
    pub fn google(package: &str) -> Self {
        Self {
            token_url: "https://oauth2.googleapis.com/token".to_owned(),
            decode_url: format!(
                "https://playintegrity.googleapis.com/v1/{package}:decodeIntegrityToken"
            ),
        }
    }
}

#[derive(Debug, Serialize)]
struct ServiceClaims<'a> {
    iss: &'a str,
    scope: &'a str,
    aud: &'a str,
    iat: i64,
    exp: i64,
}

#[derive(Debug, Deserialize)]
struct AccessToken {
    access_token: String,
    expires_in: i64,
}

#[derive(Debug, Clone)]
struct CachedToken {
    value: String,
    valid_until: Timestamp,
}

#[derive(Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
struct DecodedResponse {
    token_payload_external: IntegrityPayload,
}

/// The part of Google's verdict this server reads.
#[derive(Debug, Default, Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub struct IntegrityPayload {
    pub request_details: RequestDetails,
    pub app_integrity: AppIntegrity,
    pub device_integrity: DeviceIntegrity,
}

#[derive(Debug, Default, Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub struct RequestDetails {
    pub request_package_name: String,
    pub nonce: String,
}

#[derive(Debug, Default, Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub struct AppIntegrity {
    pub app_recognition_verdict: String,
}

#[derive(Debug, Default, Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub struct DeviceIntegrity {
    pub device_recognition_verdict: Vec<String>,
}

/// True only for the real app, from the Play Store, on a genuine device,
/// answering this very challenge.
#[must_use]
pub fn verdict_is_valid(payload: &IntegrityPayload, package: &str, nonce: &str) -> bool {
    payload.request_details.request_package_name == package
        && payload.request_details.nonce == nonce
        && payload.app_integrity.app_recognition_verdict == RECOGNIZED_APP
        && payload
            .device_integrity
            .device_recognition_verdict
            .iter()
            .any(|verdict| verdict == GENUINE_DEVICE)
}

/// Checks Android proofs through Google's Play Integrity API.
pub struct PlayIntegrity {
    client: reqwest::Client,
    package: String,
    service_email: String,
    service_key: EncodingKey,
    endpoints: PlayEndpoints,
    access_token: Mutex<Option<CachedToken>>,
}

impl PlayIntegrity {
    /// Prepares the client from the service account's PEM key.
    ///
    /// # Errors
    ///
    /// Fails if the key cannot be read.
    pub fn new(
        client: reqwest::Client,
        package: String,
        service_email: String,
        service_key_pem: &str,
        endpoints: PlayEndpoints,
    ) -> Result<Self, jsonwebtoken::errors::Error> {
        Ok(Self {
            client,
            package,
            service_email,
            service_key: EncodingKey::from_rsa_pem(service_key_pem.as_bytes())?,
            endpoints,
            access_token: Mutex::new(None),
        })
    }

    /// Checks one Play Integrity token.
    ///
    /// # Errors
    ///
    /// Returns `InvalidProof` for a refused proof, and `Unavailable` if
    /// Google cannot be reached.
    pub async fn verify(
        &self,
        token: &str,
        nonce: &str,
        now: Timestamp,
    ) -> Result<(), AuthFailure> {
        let access_token = self.access_token(now).await?;
        let response = self
            .client
            .post(&self.endpoints.decode_url)
            .bearer_auth(access_token)
            .json(&json!({ "integrity_token": token }))
            .send()
            .await
            .map_err(|_| AuthFailure::Unavailable)?;
        if response.status().is_client_error() {
            return Err(AuthFailure::InvalidProof);
        }
        let response = response
            .error_for_status()
            .map_err(|_| AuthFailure::Unavailable)?;
        let decoded: DecodedResponse = response
            .json()
            .await
            .map_err(|_| AuthFailure::Unavailable)?;

        if verdict_is_valid(&decoded.token_payload_external, &self.package, nonce) {
            Ok(())
        } else {
            Err(AuthFailure::InvalidProof)
        }
    }

    /// Google's access token lasts about an hour, so it is reused until then.
    async fn access_token(&self, now: Timestamp) -> Result<String, AuthFailure> {
        let mut cached = self.access_token.lock().await;
        if let Some(token) = cached.as_ref().filter(|token| token.valid_until > now) {
            return Ok(token.value.clone());
        }

        let assertion = self
            .signed_assertion(now)
            .map_err(|_| AuthFailure::Unavailable)?;
        let response = self
            .client
            .post(&self.endpoints.token_url)
            .header("content-type", "application/x-www-form-urlencoded")
            .body(format!("grant_type={GRANT_TYPE}&assertion={assertion}"))
            .send()
            .await
            .map_err(|_| AuthFailure::Unavailable)?
            .error_for_status()
            .map_err(|_| AuthFailure::Unavailable)?;
        let token: AccessToken = response
            .json()
            .await
            .map_err(|_| AuthFailure::Unavailable)?;

        let value = token.access_token.clone();
        *cached = Some(CachedToken {
            value: token.access_token,
            valid_until: now + SignedDuration::from_secs(token.expires_in - EXPIRY_MARGIN_SECONDS),
        });
        Ok(value)
    }

    fn signed_assertion(&self, now: Timestamp) -> Result<String, jsonwebtoken::errors::Error> {
        let claims = ServiceClaims {
            iss: &self.service_email,
            scope: SCOPE,
            aud: &self.endpoints.token_url,
            iat: now.as_second(),
            exp: (now + SignedDuration::from_hours(1)).as_second(),
        };
        encode(&Header::new(Algorithm::RS256), &claims, &self.service_key)
    }
}

#[cfg(test)]
mod tests {
    use super::{
        AppIntegrity, DeviceIntegrity, IntegrityPayload, PlayEndpoints, PlayIntegrity,
        RequestDetails, verdict_is_valid,
    };
    use crate::{
        auth::AuthFailure,
        testing::{FakeHttp, RSA_KEY_PEM, fake_http},
    };
    use base64::{Engine, engine::general_purpose::URL_SAFE_NO_PAD};
    use jiff::{SignedDuration, Timestamp};
    use serde_json::{Value, json};
    use std::sync::atomic::Ordering;

    const PACKAGE: &str = "dev.ipapps.votidien";

    fn payload() -> IntegrityPayload {
        IntegrityPayload {
            request_details: RequestDetails {
                request_package_name: PACKAGE.to_owned(),
                nonce: "nonce".to_owned(),
            },
            app_integrity: AppIntegrity {
                app_recognition_verdict: "PLAY_RECOGNIZED".to_owned(),
            },
            device_integrity: DeviceIntegrity {
                device_recognition_verdict: vec!["MEETS_DEVICE_INTEGRITY".to_owned()],
            },
        }
    }

    #[test]
    fn a_genuine_app_on_a_genuine_device_is_accepted() {
        assert!(verdict_is_valid(&payload(), PACKAGE, "nonce"));
    }

    #[test]
    fn another_package_is_refused() {
        assert!(!verdict_is_valid(&payload(), "other.app", "nonce"));
    }

    #[test]
    fn another_nonce_is_refused() {
        assert!(!verdict_is_valid(&payload(), PACKAGE, "replayed"));
    }

    #[test]
    fn a_modified_app_is_refused() {
        let mut modified = payload();
        modified.app_integrity.app_recognition_verdict = "UNRECOGNIZED_VERSION".to_owned();

        assert!(!verdict_is_valid(&modified, PACKAGE, "nonce"));
    }

    #[test]
    fn a_device_without_integrity_is_refused() {
        let mut emulator = payload();
        emulator.device_integrity.device_recognition_verdict = vec![];

        assert!(!verdict_is_valid(&emulator, PACKAGE, "nonce"));
    }

    fn now() -> Timestamp {
        "2027-01-12T12:00:00Z".parse().unwrap()
    }

    fn verdict() -> Value {
        json!({"tokenPayloadExternal": {
            "requestDetails": {"requestPackageName": PACKAGE, "nonce": "nonce"},
            "appIntegrity": {"appRecognitionVerdict": "PLAY_RECOGNIZED"},
            "deviceIntegrity": {"deviceRecognitionVerdict": ["MEETS_DEVICE_INTEGRITY"]}
        }})
    }

    fn token_answer() -> Value {
        json!({"access_token": "google-token", "expires_in": 3600})
    }

    fn client(token_url: &str, decode_url: &str) -> PlayIntegrity {
        PlayIntegrity::new(
            reqwest::Client::new(),
            PACKAGE.to_owned(),
            "service@example.iam".to_owned(),
            RSA_KEY_PEM,
            PlayEndpoints {
                token_url: token_url.to_owned(),
                decode_url: decode_url.to_owned(),
            },
        )
        .unwrap()
    }

    async fn servers(status: u16, answer: Value) -> (FakeHttp, FakeHttp) {
        (
            fake_http(200, token_answer()).await,
            fake_http(status, answer).await,
        )
    }

    #[test]
    fn google_endpoints_name_the_package() {
        let endpoints = PlayEndpoints::google(PACKAGE);

        assert_eq!(endpoints.token_url, "https://oauth2.googleapis.com/token");
        assert_eq!(
            endpoints.decode_url,
            "https://playintegrity.googleapis.com/v1/dev.ipapps.votidien:decodeIntegrityToken"
        );
    }

    #[test]
    fn an_unreadable_service_key_is_refused_at_startup() {
        let result = PlayIntegrity::new(
            reqwest::Client::new(),
            PACKAGE.to_owned(),
            "service@example.iam".to_owned(),
            "not a key",
            PlayEndpoints::google(PACKAGE),
        );

        assert!(result.is_err());
    }

    #[tokio::test]
    async fn a_good_verdict_passes() {
        let (tokens, decoder) = servers(200, verdict()).await;

        let result = client(&tokens.url, &decoder.url)
            .verify("device-token", "nonce", now())
            .await;

        assert_eq!(result, Ok(()));
    }

    #[tokio::test]
    async fn the_device_token_and_the_access_token_are_sent_to_google() {
        let (tokens, decoder) = servers(200, verdict()).await;

        client(&tokens.url, &decoder.url)
            .verify("device-token", "nonce", now())
            .await
            .unwrap();

        let request = decoder.last_request().await;
        assert!(request.authorization.contains("google-token"));
        assert!(request.body.contains("device-token"));
        let sent = tokens.last_request().await;
        assert!(
            sent.body
                .starts_with("grant_type=urn:ietf:params:oauth:grant-type:jwt-bearer&assertion=")
        );
    }

    #[tokio::test]
    async fn the_service_account_asks_google_for_one_hour() {
        let (tokens, decoder) = servers(200, verdict()).await;

        client(&tokens.url, &decoder.url)
            .verify("device-token", "nonce", now())
            .await
            .unwrap();

        let body = tokens.last_request().await.body;
        let payload = body.split('.').nth(1).unwrap();
        let claims: Value =
            serde_json::from_slice(&URL_SAFE_NO_PAD.decode(payload).unwrap()).unwrap();
        assert_eq!(claims["iss"], "service@example.iam");
        assert_eq!(
            claims["scope"],
            "https://www.googleapis.com/auth/playintegrity"
        );
        assert_eq!(claims["aud"], tokens.url);
        assert_eq!(claims["iat"], now().as_second());
        assert_eq!(claims["exp"], now().as_second() + 3600);
    }

    #[tokio::test]
    async fn a_bad_verdict_is_refused() {
        let (tokens, decoder) = servers(200, verdict()).await;

        let result = client(&tokens.url, &decoder.url)
            .verify("device-token", "replayed", now())
            .await;

        assert_eq!(result, Err(AuthFailure::InvalidProof));
    }

    #[tokio::test]
    async fn a_token_refused_by_google_is_an_invalid_proof() {
        let (tokens, decoder) = servers(400, json!({})).await;

        let result = client(&tokens.url, &decoder.url)
            .verify("device-token", "nonce", now())
            .await;

        assert_eq!(result, Err(AuthFailure::InvalidProof));
    }

    #[tokio::test]
    async fn a_failing_google_is_unavailable() {
        let (tokens, decoder) = servers(500, json!({})).await;

        let result = client(&tokens.url, &decoder.url)
            .verify("device-token", "nonce", now())
            .await;

        assert_eq!(result, Err(AuthFailure::Unavailable));
    }

    #[tokio::test]
    async fn an_unreadable_verdict_is_unavailable() {
        let (tokens, decoder) = servers(200, json!({"not": "a verdict"})).await;

        let result = client(&tokens.url, &decoder.url)
            .verify("device-token", "nonce", now())
            .await;

        assert_eq!(result, Err(AuthFailure::Unavailable));
    }

    #[tokio::test]
    async fn an_unreachable_decoder_is_unavailable() {
        let tokens = fake_http(200, token_answer()).await;

        let result = client(&tokens.url, "http://127.0.0.1:1/decode")
            .verify("device-token", "nonce", now())
            .await;

        assert_eq!(result, Err(AuthFailure::Unavailable));
    }

    #[tokio::test]
    async fn an_unreachable_token_service_is_unavailable() {
        let result = client("http://127.0.0.1:1/token", "http://127.0.0.1:1/decode")
            .verify("device-token", "nonce", now())
            .await;

        assert_eq!(result, Err(AuthFailure::Unavailable));
    }

    #[tokio::test]
    async fn a_failing_token_service_is_unavailable() {
        let tokens = fake_http(500, json!({})).await;
        let decoder = fake_http(200, verdict()).await;

        let result = client(&tokens.url, &decoder.url)
            .verify("device-token", "nonce", now())
            .await;

        assert_eq!(result, Err(AuthFailure::Unavailable));
    }

    #[tokio::test]
    async fn an_unreadable_token_answer_is_unavailable() {
        let tokens = fake_http(200, json!({"nothing": true})).await;
        let decoder = fake_http(200, verdict()).await;

        let result = client(&tokens.url, &decoder.url)
            .verify("device-token", "nonce", now())
            .await;

        assert_eq!(result, Err(AuthFailure::Unavailable));
    }

    #[tokio::test]
    async fn the_access_token_is_reused_until_it_nears_expiry() {
        let (tokens, decoder) = servers(200, verdict()).await;
        let client = client(&tokens.url, &decoder.url);

        client.verify("t", "nonce", now()).await.unwrap();
        client
            .verify("t", "nonce", now() + SignedDuration::from_secs(3539))
            .await
            .unwrap();
        assert_eq!(tokens.calls.load(Ordering::SeqCst), 1);

        client
            .verify("t", "nonce", now() + SignedDuration::from_secs(3540))
            .await
            .unwrap();
        assert_eq!(tokens.calls.load(Ordering::SeqCst), 2);
    }
}
