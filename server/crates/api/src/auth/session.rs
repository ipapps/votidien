use domain::{identity::Secret, ids::VoterKey};
use jiff::{SignedDuration, Timestamp};
use jsonwebtoken::{Algorithm, DecodingKey, EncodingKey, Header, Validation, decode, encode};
use serde::{Deserialize, Serialize};

const ISSUER: &str = "votidien";
/// A session lasts 30 days, so that the attestation stays occasional.
pub const SESSION_DAYS: i64 = 30;
/// A web session lasts 48 hours: a browser proves less than a phone, so it
/// proves it more often.
pub const WEB_SESSION_HOURS: i64 = 48;

/// Where a session was opened.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Channel {
    App,
    Web,
}

impl Channel {
    const fn session_hours(self) -> i64 {
        match self {
            Self::App => SESSION_DAYS * 24,
            Self::Web => WEB_SESSION_HOURS,
        }
    }
}

/// Who holds a valid session, and where they opened it.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Session {
    pub voter: VoterKey,
    pub channel: Channel,
}

#[derive(Debug, Serialize, Deserialize)]
struct Claims {
    iss: String,
    sub: String,
    iat: i64,
    exp: i64,
    /// Absent from the sessions of the app, the older ones included.
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    web: bool,
}

/// Issues and checks this server's own session tokens.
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
        channel: Channel,
        now: Timestamp,
    ) -> Result<String, jsonwebtoken::errors::Error> {
        let claims = Claims {
            iss: ISSUER.to_owned(),
            sub: voter.as_str().to_owned(),
            iat: now.as_second(),
            exp: (now + SignedDuration::from_hours(channel.session_hours())).as_second(),
            web: channel == Channel::Web,
        };
        encode(&Header::new(Algorithm::HS256), &claims, &self.encoding)
    }

    /// Returns a session if it is valid, or `None`.
    #[must_use]
    pub fn verify(&self, token: &str, now: Timestamp) -> Option<Session> {
        let mut validation = Validation::new(Algorithm::HS256);
        // Expiry is checked below against the injected clock.
        validation.validate_exp = false;
        validation.set_required_spec_claims(&["iss", "sub", "exp"]);
        validation.set_issuer(&[ISSUER]);

        let claims = decode::<Claims>(token, &self.decoding, &validation)
            .ok()?
            .claims;
        if claims.exp <= now.as_second() {
            return None;
        }
        Some(Session {
            voter: VoterKey::from_hex(&claims.sub)?,
            channel: if claims.web {
                Channel::Web
            } else {
                Channel::App
            },
        })
    }
}

#[cfg(test)]
mod tests {
    use super::{Channel, Claims, Session, Sessions};
    use domain::{identity::Secret, ids::VoterKey};
    use jiff::{SignedDuration, Timestamp};
    use jsonwebtoken::{Algorithm, Header, encode};
    use serde_json::json;

    fn sessions(fill: &str) -> Sessions {
        Sessions::new(&Secret::from_hex(&fill.repeat(32)).unwrap())
    }

    fn voter() -> VoterKey {
        VoterKey::from_hex(&"a".repeat(64)).unwrap()
    }

    fn now() -> Timestamp {
        "2027-01-12T12:00:00Z".parse().unwrap()
    }

    fn session(channel: Channel) -> Session {
        Session {
            voter: voter(),
            channel,
        }
    }

    #[test]
    fn a_session_gives_back_its_voter_and_its_channel() {
        for channel in [Channel::App, Channel::Web] {
            let token = sessions("11").issue(&voter(), channel, now()).unwrap();

            assert_eq!(sessions("11").verify(&token, now()), Some(session(channel)));
        }
    }

    /// The phones keep their session for thirty days, across an update of the
    /// server that first told the channels apart.
    #[test]
    fn a_session_without_a_channel_is_one_of_the_app() {
        let claims = json!({
            "iss": "votidien",
            "sub": "a".repeat(64),
            "iat": now().as_second(),
            "exp": now().as_second() + 60,
        });
        let token = encode(
            &Header::new(Algorithm::HS256),
            &claims,
            &sessions("11").encoding,
        )
        .unwrap();

        assert_eq!(
            sessions("11").verify(&token, now()),
            Some(session(Channel::App))
        );
    }

    #[test]
    fn a_session_of_the_app_keeps_its_old_form() {
        let claims = |web| Claims {
            iss: "votidien".to_owned(),
            sub: "voter".to_owned(),
            iat: 1,
            exp: 2,
            web,
        };

        assert_eq!(
            serde_json::to_value(claims(false)).unwrap(),
            json!({"iss": "votidien", "sub": "voter", "iat": 1, "exp": 2})
        );
        assert_eq!(serde_json::to_value(claims(true)).unwrap()["web"], true);
    }

    #[test]
    fn a_session_must_name_a_real_voter() {
        let claims = json!({
            "iss": "votidien",
            "sub": "nobody",
            "exp": now().as_second() + 60,
            "iat": now().as_second(),
        });
        let token = encode(
            &Header::new(Algorithm::HS256),
            &claims,
            &sessions("11").encoding,
        )
        .unwrap();

        assert_eq!(sessions("11").verify(&token, now()), None);
    }

    #[test]
    fn a_session_lasts_thirty_days() {
        assert_lasts(Channel::App, 30 * 24);
    }

    #[test]
    fn a_web_session_lasts_forty_eight_hours() {
        assert_lasts(Channel::Web, 48);
    }

    fn assert_lasts(channel: Channel, hours: i64) {
        let token = sessions("11").issue(&voter(), channel, now()).unwrap();
        let expired = now() + SignedDuration::from_hours(hours);
        let almost = expired - SignedDuration::from_secs(1);

        assert_eq!(
            sessions("11").verify(&token, almost),
            Some(session(channel))
        );
        assert_eq!(sessions("11").verify(&token, expired), None);
    }

    #[test]
    fn a_session_signed_with_another_secret_is_refused() {
        let token = sessions("22").issue(&voter(), Channel::App, now()).unwrap();

        assert_eq!(sessions("11").verify(&token, now()), None);
    }

    #[test]
    fn garbage_is_refused() {
        assert_eq!(sessions("11").verify("not a token", now()), None);
    }
}
