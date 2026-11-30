use super::AuthFailure;
use async_trait::async_trait;
use domain::identity::Provider;
use jsonwebtoken::{Algorithm, DecodingKey, Validation, decode, decode_header, jwk::JwkSet};
use serde::Deserialize;
use std::time::Duration;
use tokio::{sync::RwLock, time::Instant};

/// Clock tolerance between Google or Apple and this server.
const LEEWAY_SECONDS: u64 = 30;
/// A token signed with an unknown key cannot trigger more than one download
/// per period, so a flood of fake tokens does not reach Google or Apple.
const REFRESH_INTERVAL: Duration = Duration::from_secs(60);

/// Checks an identity token and returns the account's `sub`.
#[async_trait]
pub trait IdTokens: Send + Sync {
    async fn subject(&self, provider: Provider, token: &str) -> Result<String, AuthFailure>;

    /// The same check, for a token that must also carry `nonce`. It was asked
    /// for this one request, so a stolen token cannot be replayed.
    async fn subject_with_nonce(
        &self,
        provider: Provider,
        token: &str,
        nonce: &str,
    ) -> Result<String, AuthFailure>;
}

/// Only the `sub` and the `nonce` are read: the email, name and photo are
/// never parsed.
#[derive(Debug, Deserialize)]
struct Claims {
    sub: String,
    #[serde(default)]
    nonce: Option<String>,
}

/// What is expected from one provider.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ProviderSettings {
    pub keys_url: String,
    pub issuers: Vec<String>,
    pub audiences: Vec<String>,
}

#[derive(Default)]
struct Cache {
    keys: Option<JwkSet>,
    fetched_at: Option<Instant>,
}

struct ProviderKeys {
    settings: ProviderSettings,
    cache: RwLock<Cache>,
}

impl ProviderKeys {
    fn new(settings: ProviderSettings) -> Self {
        Self {
            settings,
            cache: RwLock::new(Cache::default()),
        }
    }

    async fn key(&self, client: &reqwest::Client, id: &str) -> Result<DecodingKey, AuthFailure> {
        if let Some(key) = find_key(self.cache.read().await.keys.as_ref(), id) {
            return Ok(key);
        }

        let mut cache = self.cache.write().await;
        if cache
            .fetched_at
            .is_none_or(|at| at.elapsed() >= REFRESH_INTERVAL)
        {
            cache.keys = Some(download_keys(client, &self.settings.keys_url).await?);
            cache.fetched_at = Some(Instant::now());
        }
        find_key(cache.keys.as_ref(), id).ok_or(AuthFailure::InvalidToken)
    }
}

fn find_key(keys: Option<&JwkSet>, id: &str) -> Option<DecodingKey> {
    DecodingKey::from_jwk(keys?.find(id)?).ok()
}

async fn download_keys(client: &reqwest::Client, url: &str) -> Result<JwkSet, AuthFailure> {
    let response = client.get(url).send().await;
    let response = response.map_err(|_| AuthFailure::Unavailable)?;
    let response = response
        .error_for_status()
        .map_err(|_| AuthFailure::Unavailable)?;
    response.json().await.map_err(|_| AuthFailure::Unavailable)
}

/// Verifies tokens against the public keys of Google and Apple.
pub struct JwksVerifier {
    client: reqwest::Client,
    google: ProviderKeys,
    apple: ProviderKeys,
}

impl JwksVerifier {
    #[must_use]
    pub fn new(client: reqwest::Client, google: ProviderSettings, apple: ProviderSettings) -> Self {
        Self {
            client,
            google: ProviderKeys::new(google),
            apple: ProviderKeys::new(apple),
        }
    }
}

impl JwksVerifier {
    async fn claims(&self, provider: Provider, token: &str) -> Result<Claims, AuthFailure> {
        let keys = match provider {
            Provider::Google => &self.google,
            Provider::Apple => &self.apple,
        };
        let header = decode_header(token).map_err(|_| AuthFailure::InvalidToken)?;
        if !matches!(header.alg, Algorithm::RS256 | Algorithm::ES256) {
            return Err(AuthFailure::InvalidToken);
        }
        let key_id = header.kid.ok_or(AuthFailure::InvalidToken)?;
        let key = keys.key(&self.client, &key_id).await?;

        let mut validation = Validation::new(header.alg);
        validation.leeway = LEEWAY_SECONDS;
        validation.set_required_spec_claims(&["exp", "iss", "aud", "sub"]);
        validation.set_issuer(&keys.settings.issuers);
        validation.set_audience(&keys.settings.audiences);

        let claims = decode::<Claims>(token, &key, &validation)
            .map_err(|_| AuthFailure::InvalidToken)?
            .claims;
        if claims.sub.is_empty() {
            return Err(AuthFailure::InvalidToken);
        }
        Ok(claims)
    }
}

#[async_trait]
impl IdTokens for JwksVerifier {
    async fn subject(&self, provider: Provider, token: &str) -> Result<String, AuthFailure> {
        Ok(self.claims(provider, token).await?.sub)
    }

    async fn subject_with_nonce(
        &self,
        provider: Provider,
        token: &str,
        nonce: &str,
    ) -> Result<String, AuthFailure> {
        let claims = self.claims(provider, token).await?;
        if claims.nonce.as_deref() == Some(nonce) {
            Ok(claims.sub)
        } else {
            Err(AuthFailure::InvalidToken)
        }
    }
}

#[cfg(test)]
mod tests {
    use super::{IdTokens, JwksVerifier, ProviderSettings};
    use crate::{
        auth::AuthFailure,
        testing::{fake_http, jwks_json, rsa_key, signed_token},
    };
    use domain::identity::Provider;
    use jiff::{SignedDuration, Timestamp};
    use jsonwebtoken::{Algorithm, EncodingKey, Header, encode};
    use serde_json::{Value, json};
    use std::sync::atomic::Ordering;

    const GOOGLE: &str = "https://accounts.google.com";
    const APPLE: &str = "https://appleid.apple.com";

    fn expires(seconds: i64) -> i64 {
        (Timestamp::now() + SignedDuration::from_secs(seconds)).as_second()
    }

    fn claims(issuer: &str, audience: &str) -> Value {
        json!({"iss": issuer, "aud": audience, "sub": "12345", "exp": expires(3600)})
    }

    fn settings(url: &str, issuer: &str, audience: &str) -> ProviderSettings {
        ProviderSettings {
            keys_url: url.to_owned(),
            issuers: vec![issuer.to_owned()],
            audiences: vec![audience.to_owned()],
        }
    }

    async fn verifier() -> (JwksVerifier, std::sync::Arc<std::sync::atomic::AtomicUsize>) {
        let server = fake_http(200, jwks_json()).await;
        let verifier = JwksVerifier::new(
            reqwest::Client::new(),
            settings(&server.url, GOOGLE, "web-client"),
            settings(&server.url, APPLE, "dev.ipapps.votidien"),
        );
        (verifier, server.calls)
    }

    async fn subject(claims: &Value) -> Result<String, AuthFailure> {
        let (verifier, _) = verifier().await;
        verifier
            .subject(Provider::Google, &signed_token(claims))
            .await
    }

    #[tokio::test]
    async fn a_valid_google_token_gives_its_subject() {
        assert_eq!(
            subject(&claims(GOOGLE, "web-client")).await.unwrap(),
            "12345"
        );
    }

    async fn subject_with_nonce(claims: &Value, nonce: &str) -> Result<String, AuthFailure> {
        let (verifier, _) = verifier().await;
        verifier
            .subject_with_nonce(Provider::Google, &signed_token(claims), nonce)
            .await
    }

    #[tokio::test]
    async fn a_token_with_the_expected_nonce_gives_its_subject() {
        let mut asked = claims(GOOGLE, "web-client");
        asked["nonce"] = json!("challenge");

        assert_eq!(
            subject_with_nonce(&asked, "challenge").await.unwrap(),
            "12345"
        );
    }

    #[tokio::test]
    async fn a_token_with_another_nonce_is_refused() {
        let mut asked = claims(GOOGLE, "web-client");
        asked["nonce"] = json!("another");

        assert_eq!(
            subject_with_nonce(&asked, "challenge").await,
            Err(AuthFailure::InvalidToken)
        );
    }

    #[tokio::test]
    async fn a_token_without_a_nonce_is_refused_where_one_is_expected() {
        assert_eq!(
            subject_with_nonce(&claims(GOOGLE, "web-client"), "challenge").await,
            Err(AuthFailure::InvalidToken)
        );
    }

    #[tokio::test]
    async fn a_nonce_does_not_excuse_an_invalid_token() {
        let mut expired = claims(GOOGLE, "web-client");
        expired["nonce"] = json!("challenge");
        expired["exp"] = json!(expires(-60));

        assert_eq!(
            subject_with_nonce(&expired, "challenge").await,
            Err(AuthFailure::InvalidToken)
        );
    }

    #[tokio::test]
    async fn a_valid_apple_token_gives_its_subject() {
        let (verifier, _) = verifier().await;
        let token = signed_token(&claims(APPLE, "dev.ipapps.votidien"));

        assert_eq!(
            verifier.subject(Provider::Apple, &token).await.unwrap(),
            "12345"
        );
    }

    #[tokio::test]
    async fn an_apple_token_is_refused_as_a_google_token() {
        let (verifier, _) = verifier().await;
        let token = signed_token(&claims(APPLE, "dev.ipapps.votidien"));

        assert_eq!(
            verifier.subject(Provider::Google, &token).await,
            Err(AuthFailure::InvalidToken)
        );
    }

    #[tokio::test]
    async fn a_wrong_audience_is_refused() {
        assert_eq!(
            subject(&claims(GOOGLE, "another-app")).await,
            Err(AuthFailure::InvalidToken)
        );
    }

    #[tokio::test]
    async fn a_wrong_issuer_is_refused() {
        assert_eq!(
            subject(&claims("https://evil.example", "web-client")).await,
            Err(AuthFailure::InvalidToken)
        );
    }

    #[tokio::test]
    async fn an_expired_token_is_refused() {
        let mut expired = claims(GOOGLE, "web-client");
        expired["exp"] = json!(expires(-60));

        assert_eq!(subject(&expired).await, Err(AuthFailure::InvalidToken));
    }

    #[tokio::test]
    async fn a_token_just_expired_is_tolerated() {
        let mut recent = claims(GOOGLE, "web-client");
        recent["exp"] = json!(expires(-10));

        assert_eq!(subject(&recent).await.unwrap(), "12345");
    }

    #[tokio::test]
    async fn a_token_without_a_subject_is_refused() {
        let mut empty = claims(GOOGLE, "web-client");
        empty["sub"] = json!("");

        assert_eq!(subject(&empty).await, Err(AuthFailure::InvalidToken));
    }

    #[tokio::test]
    async fn a_token_signed_with_a_shared_secret_is_refused() {
        let (verifier, calls) = verifier().await;
        let mut header = Header::new(Algorithm::HS256);
        header.kid = Some("test-key".to_owned());
        let forged = encode(
            &header,
            &claims(GOOGLE, "web-client"),
            &EncodingKey::from_secret(b"public key used as a secret"),
        )
        .unwrap();

        assert_eq!(
            verifier.subject(Provider::Google, &forged).await,
            Err(AuthFailure::InvalidToken)
        );
        assert_eq!(calls.load(Ordering::SeqCst), 0);
    }

    #[tokio::test]
    async fn a_token_without_a_key_id_is_refused() {
        let (verifier, _) = verifier().await;
        let unnamed = encode(
            &Header::new(Algorithm::RS256),
            &claims(GOOGLE, "web-client"),
            &rsa_key(),
        )
        .unwrap();

        assert_eq!(
            verifier.subject(Provider::Google, &unnamed).await,
            Err(AuthFailure::InvalidToken)
        );
    }

    #[tokio::test]
    async fn garbage_is_refused() {
        let (verifier, _) = verifier().await;

        assert_eq!(
            verifier.subject(Provider::Google, "not a token").await,
            Err(AuthFailure::InvalidToken)
        );
    }

    #[tokio::test]
    async fn keys_are_downloaded_once() {
        let (verifier, calls) = verifier().await;
        let token = signed_token(&claims(GOOGLE, "web-client"));

        verifier.subject(Provider::Google, &token).await.unwrap();
        verifier.subject(Provider::Google, &token).await.unwrap();

        assert_eq!(calls.load(Ordering::SeqCst), 1);
    }

    #[tokio::test]
    async fn unknown_keys_cannot_force_repeated_downloads() {
        let (verifier, calls) = verifier().await;
        let mut header = Header::new(Algorithm::RS256);
        header.kid = Some("unknown".to_owned());
        let token = encode(&header, &claims(GOOGLE, "web-client"), &rsa_key()).unwrap();

        for _ in 0..3 {
            assert_eq!(
                verifier.subject(Provider::Google, &token).await,
                Err(AuthFailure::InvalidToken)
            );
        }

        assert_eq!(calls.load(Ordering::SeqCst), 1);
    }

    #[tokio::test(start_paused = true)]
    async fn keys_are_refreshed_after_the_interval() {
        let (verifier, calls) = verifier().await;
        let mut header = Header::new(Algorithm::RS256);
        header.kid = Some("unknown".to_owned());
        let token = encode(&header, &claims(GOOGLE, "web-client"), &rsa_key()).unwrap();

        verifier.subject(Provider::Google, &token).await.ok();
        tokio::time::advance(super::REFRESH_INTERVAL).await;
        verifier.subject(Provider::Google, &token).await.ok();

        assert_eq!(calls.load(Ordering::SeqCst), 2);
    }

    #[tokio::test]
    async fn a_failing_key_server_is_reported_as_unavailable() {
        let server = fake_http(500, json!({})).await;
        let verifier = JwksVerifier::new(
            reqwest::Client::new(),
            settings(&server.url, GOOGLE, "web-client"),
            settings(&server.url, APPLE, "dev.ipapps.votidien"),
        );

        assert_eq!(
            verifier
                .subject(
                    Provider::Google,
                    &signed_token(&claims(GOOGLE, "web-client"))
                )
                .await,
            Err(AuthFailure::Unavailable)
        );
    }

    #[tokio::test]
    async fn an_unreachable_key_server_is_reported_as_unavailable() {
        let verifier = JwksVerifier::new(
            reqwest::Client::new(),
            settings("http://127.0.0.1:1/keys", GOOGLE, "web-client"),
            settings("http://127.0.0.1:1/keys", APPLE, "dev.ipapps.votidien"),
        );

        assert_eq!(
            verifier
                .subject(
                    Provider::Google,
                    &signed_token(&claims(GOOGLE, "web-client"))
                )
                .await,
            Err(AuthFailure::Unavailable)
        );
    }

    #[tokio::test]
    async fn an_unreadable_key_list_is_reported_as_unavailable() {
        let server = fake_http(200, json!({"not": "keys"})).await;
        let verifier = JwksVerifier::new(
            reqwest::Client::new(),
            settings(&server.url, GOOGLE, "web-client"),
            settings(&server.url, APPLE, "dev.ipapps.votidien"),
        );

        assert_eq!(
            verifier
                .subject(
                    Provider::Google,
                    &signed_token(&claims(GOOGLE, "web-client"))
                )
                .await,
            Err(AuthFailure::Unavailable)
        );
    }
}
