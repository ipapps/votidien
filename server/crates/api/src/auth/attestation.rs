use super::{AuthFailure, play_integrity::PlayIntegrity, session::Channel, turnstile::Turnstile};
use appattest::attestation::Attestation;
use async_trait::async_trait;
use jiff::Timestamp;

/// Apple's root for App Attest, checked once and kept in the repository.
pub const APPLE_ROOT_PEM: &[u8] = include_bytes!("../../certs/apple_app_attestation_root_ca.pem");

/// What a device sends to prove it runs the real app, or the voting page to
/// prove that a person seems to be there.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum DeviceProof {
    Apple { key_id: String, attestation: String },
    Google { token: String },
    Web { ticket: String },
}

impl DeviceProof {
    /// The proof alone decides what kind of session may follow: a browser
    /// cannot pass for a phone, whose proof it does not have.
    #[must_use]
    pub const fn channel(&self) -> Channel {
        match self {
            Self::Apple { .. } | Self::Google { .. } => Channel::App,
            Self::Web { .. } => Channel::Web,
        }
    }
}

/// Checks a proof, which is never stored.
#[async_trait]
pub trait DeviceAttestation: Send + Sync {
    async fn verify(
        &self,
        proof: &DeviceProof,
        nonce: &str,
        now: Timestamp,
    ) -> Result<(), AuthFailure>;
}

/// Checks an App Attest object against Apple's root certificate.
///
/// # Errors
///
/// Returns `InvalidProof` if any step of Apple's verification fails.
pub fn verify_app_attest(
    attestation: &str,
    key_id: &str,
    nonce: &str,
    app_id: &str,
    root_pem: &[u8],
) -> Result<(), AuthFailure> {
    let bytes = Attestation::decode_base64(attestation).map_err(|_| AuthFailure::InvalidProof)?;
    let parsed = Attestation::from_cbor_bytes(&bytes).map_err(|_| AuthFailure::InvalidProof)?;
    parsed
        .verify(nonce, app_id, key_id, root_pem)
        .map(|_| ())
        .map_err(|_| AuthFailure::InvalidProof)
}

/// The real checks: Apple on iOS, Google on Android, Cloudflare on the web.
pub struct RealAttestation {
    pub apple_app_id: String,
    pub play_integrity: PlayIntegrity,
    pub turnstile: Turnstile,
}

#[async_trait]
impl DeviceAttestation for RealAttestation {
    async fn verify(
        &self,
        proof: &DeviceProof,
        nonce: &str,
        now: Timestamp,
    ) -> Result<(), AuthFailure> {
        match proof {
            DeviceProof::Apple {
                key_id,
                attestation,
            } => verify_app_attest(
                attestation,
                key_id,
                nonce,
                &self.apple_app_id,
                APPLE_ROOT_PEM,
            ),
            DeviceProof::Google { token } => self.play_integrity.verify(token, nonce, now).await,
            DeviceProof::Web { ticket } => self.turnstile.verify(ticket, nonce).await,
        }
    }
}

#[cfg(test)]
mod tests {
    use super::{
        APPLE_ROOT_PEM, DeviceAttestation, DeviceProof, RealAttestation, verify_app_attest,
    };
    use crate::{
        auth::{
            AuthFailure,
            play_integrity::{PlayEndpoints, PlayIntegrity},
            session::Channel,
            turnstile::Turnstile,
        },
        config::HiddenText,
        testing::{RSA_KEY_PEM, fake_http},
    };
    use appattest::testing::{TEST_ROOT_CA_CERT_PEM, build_test_attestation};
    use base64::{Engine, engine::general_purpose::STANDARD};
    use jiff::Timestamp;
    use serde_json::json;

    const APP_ID: &str = "TEAMID.dev.ipapps.votidien";

    #[test]
    fn apple_root_is_the_real_certificate() {
        let pem = std::str::from_utf8(APPLE_ROOT_PEM).unwrap();

        assert!(pem.starts_with("-----BEGIN CERTIFICATE-----"));
    }

    #[test]
    fn a_valid_attestation_passes() {
        let device = build_test_attestation("nonce", APP_ID);

        let result = verify_app_attest(
            &STANDARD.encode(&device.cbor),
            &device.key_id,
            "nonce",
            APP_ID,
            TEST_ROOT_CA_CERT_PEM,
        );

        assert_eq!(result, Ok(()));
    }

    #[test]
    fn an_attestation_for_another_nonce_is_refused() {
        let device = build_test_attestation("nonce", APP_ID);

        let result = verify_app_attest(
            &STANDARD.encode(&device.cbor),
            &device.key_id,
            "replayed",
            APP_ID,
            TEST_ROOT_CA_CERT_PEM,
        );

        assert_eq!(result, Err(AuthFailure::InvalidProof));
    }

    #[test]
    fn an_attestation_for_another_app_is_refused() {
        let device = build_test_attestation("nonce", "TEAMID.other.app");

        let result = verify_app_attest(
            &STANDARD.encode(&device.cbor),
            &device.key_id,
            "nonce",
            APP_ID,
            TEST_ROOT_CA_CERT_PEM,
        );

        assert_eq!(result, Err(AuthFailure::InvalidProof));
    }

    #[test]
    fn an_attestation_from_a_fake_authority_is_refused_by_the_apple_root() {
        let device = build_test_attestation("nonce", APP_ID);

        let result = verify_app_attest(
            &STANDARD.encode(&device.cbor),
            &device.key_id,
            "nonce",
            APP_ID,
            APPLE_ROOT_PEM,
        );

        assert_eq!(result, Err(AuthFailure::InvalidProof));
    }

    #[test]
    fn garbage_is_refused() {
        let invalid_base64 = verify_app_attest("###", "key", "nonce", APP_ID, APPLE_ROOT_PEM);
        let invalid_object = verify_app_attest("AAAA", "key", "nonce", APP_ID, APPLE_ROOT_PEM);

        assert_eq!(invalid_base64, Err(AuthFailure::InvalidProof));
        assert_eq!(invalid_object, Err(AuthFailure::InvalidProof));
    }

    async fn real_attestation(answer: serde_json::Value) -> RealAttestation {
        let tokens = fake_http(200, json!({"access_token": "t", "expires_in": 3600})).await;
        let decoder = fake_http(200, answer).await;
        let cloudflare = fake_http(
            200,
            json!({
                "success": true,
                "hostname": "votidien.example",
                "action": "connexion",
                "cdata": "nonce",
            }),
        )
        .await;
        RealAttestation {
            apple_app_id: APP_ID.to_owned(),
            play_integrity: PlayIntegrity::new(
                reqwest::Client::new(),
                "dev.ipapps.votidien".to_owned(),
                "service@example.iam".to_owned(),
                RSA_KEY_PEM,
                PlayEndpoints {
                    token_url: tokens.url,
                    decode_url: decoder.url,
                },
            )
            .unwrap(),
            turnstile: Turnstile::new(
                reqwest::Client::new(),
                HiddenText::new("secret".to_owned()),
                "votidien.example".to_owned(),
                cloudflare.url,
            ),
        }
    }

    #[test]
    fn only_a_web_proof_opens_a_web_session() {
        let apple = DeviceProof::Apple {
            key_id: String::new(),
            attestation: String::new(),
        };
        let google = DeviceProof::Google {
            token: String::new(),
        };
        let web = DeviceProof::Web {
            ticket: String::new(),
        };

        assert_eq!(apple.channel(), Channel::App);
        assert_eq!(google.channel(), Channel::App);
        assert_eq!(web.channel(), Channel::Web);
    }

    #[tokio::test]
    async fn a_web_proof_goes_to_turnstile() {
        let verifier = real_attestation(json!({})).await;
        let proof = DeviceProof::Web {
            ticket: "ticket".to_owned(),
        };
        let now: Timestamp = "2027-01-12T12:00:00Z".parse().unwrap();

        assert_eq!(verifier.verify(&proof, "nonce", now).await, Ok(()));
        assert_eq!(
            verifier.verify(&proof, "another", now).await,
            Err(AuthFailure::InvalidProof)
        );
    }

    #[tokio::test]
    async fn an_android_proof_goes_to_play_integrity() {
        let verifier = real_attestation(json!({"tokenPayloadExternal": {
            "requestDetails": {"requestPackageName": "dev.ipapps.votidien", "nonce": "nonce"},
            "appIntegrity": {"appRecognitionVerdict": "PLAY_RECOGNIZED"},
            "deviceIntegrity": {"deviceRecognitionVerdict": ["MEETS_DEVICE_INTEGRITY"]}
        }}))
        .await;
        let proof = DeviceProof::Google {
            token: "device".to_owned(),
        };
        let now: Timestamp = "2027-01-12T12:00:00Z".parse().unwrap();

        assert_eq!(verifier.verify(&proof, "nonce", now).await, Ok(()));
    }

    #[tokio::test]
    async fn an_ios_proof_goes_to_app_attest() {
        let verifier = real_attestation(json!({})).await;
        let proof = DeviceProof::Apple {
            key_id: "key".to_owned(),
            attestation: "###".to_owned(),
        };
        let now: Timestamp = "2027-01-12T12:00:00Z".parse().unwrap();

        assert_eq!(
            verifier.verify(&proof, "nonce", now).await,
            Err(AuthFailure::InvalidProof)
        );
    }
}
