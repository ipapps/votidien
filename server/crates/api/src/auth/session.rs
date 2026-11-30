use domain::{identity::Secret, ids::VoterKey};
use jiff::{SignedDuration, Timestamp};
use jsonwebtoken::{Algorithm, DecodingKey, EncodingKey, Header, Validation, decode, encode};
use serde::{Deserialize, Serialize};

const ISSUER: &str = "votidien";
/// A session lasts 30 days, so that the attestation stays occasional.
pub const SESSION_DAYS: i64 = 30;

#[derive(Debug, Serialize, Deserialize)]
struct Claims {
    iss: String,
    sub: String,
    iat: i64,
    exp: i64,
}

/// Issues and checks the app's own session tokens.
pub struct Sessions {
    encoding: EncodingKey,
    decoding: DecodingKey,
}

impl Sessions {
    #[must_use]
    pub fn new(secret: &Secret) -> Self {
        Self {
            encoding: EncodingKey::from_secret(secret.as_bytes()),
            decoding: DecodingKey::from_secret(secret.as_bytes()),
        }
    }

    /// Issues a session for a voter.
    ///
    /// # Errors
    ///
    /// Fails if the token cannot be signed.
    pub fn issue(
        &self,
        voter: &VoterKey,
        now: Timestamp,
    ) -> Result<String, jsonwebtoken::errors::Error> {
        let claims = Claims {
            iss: ISSUER.to_owned(),
            sub: voter.as_str().to_owned(),
            iat: now.as_second(),
            exp: (now + SignedDuration::from_hours(SESSION_DAYS * 24)).as_second(),
        };
        encode(&Header::new(Algorithm::HS256), &claims, &self.encoding)
    }

    /// Returns the voter of a valid session, or `None`.
    #[must_use]
    pub fn verify(&self, token: &str, now: Timestamp) -> Option<VoterKey> {
        let mut validation = Validation::new(Algorithm::HS256);
        // Expiry is checked below against the injected clock.
        validation.validate_exp = false;
        validation.set_required_spec_claims(&["iss", "sub", "exp"]);
        validation.set_issuer(&[ISSUER]);

        let claims = decode::<Claims>(token, &self.decoding, &validation)
            .ok()?
            .claims;
        (claims.exp > now.as_second())
            .then(|| VoterKey::from_hex(&claims.sub))
            .flatten()
    }
}

#[cfg(test)]
mod tests {
    use super::Sessions;
    use domain::{identity::Secret, ids::VoterKey};
    use jiff::{SignedDuration, Timestamp};

    fn sessions(fill: &str) -> Sessions {
        Sessions::new(&Secret::from_hex(&fill.repeat(32)).unwrap())
    }

    fn voter() -> VoterKey {
        VoterKey::from_hex(&"a".repeat(64)).unwrap()
    }

    fn now() -> Timestamp {
        "2027-01-12T12:00:00Z".parse().unwrap()
    }

    #[test]
    fn a_session_gives_back_its_voter() {
        let token = sessions("11").issue(&voter(), now()).unwrap();

        assert_eq!(sessions("11").verify(&token, now()), Some(voter()));
    }

    #[test]
    fn a_session_lasts_thirty_days() {
        let token = sessions("11").issue(&voter(), now()).unwrap();
        let almost = now() + SignedDuration::from_hours(30 * 24) - SignedDuration::from_secs(1);
        let expired = now() + SignedDuration::from_hours(30 * 24);

        assert_eq!(sessions("11").verify(&token, almost), Some(voter()));
        assert_eq!(sessions("11").verify(&token, expired), None);
    }

    #[test]
    fn a_session_signed_with_another_secret_is_refused() {
        let token = sessions("22").issue(&voter(), now()).unwrap();

        assert_eq!(sessions("11").verify(&token, now()), None);
    }

    #[test]
    fn garbage_is_refused() {
        assert_eq!(sessions("11").verify("not a token", now()), None);
    }
}
