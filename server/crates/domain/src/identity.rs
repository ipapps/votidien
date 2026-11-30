use crate::ids::VoterKey;
use hmac::{Hmac, KeyInit, Mac};
use sha2::Sha256;
use std::fmt;

/// Who vouches for a voter.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Provider {
    Google,
    Apple,
}

impl Provider {
    const fn prefix(self) -> &'static str {
        match self {
            Self::Google => "google",
            Self::Apple => "apple",
        }
    }
}

/// A secret value. `Debug` hides it so that it can never reach a log.
#[derive(Clone, PartialEq, Eq)]
pub struct Secret(Vec<u8>);

impl Secret {
    const MINIMUM_BYTES: usize = 32;

    /// Reads a secret written in hex. Returns `None` if it is not valid hex or
    /// is shorter than 32 bytes.
    #[must_use]
    pub fn from_hex(value: &str) -> Option<Self> {
        let bytes = hex::decode(value).ok()?;
        (bytes.len() >= Self::MINIMUM_BYTES).then_some(Self(bytes))
    }

    #[must_use]
    pub fn as_bytes(&self) -> &[u8] {
        &self.0
    }
}

impl fmt::Debug for Secret {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        formatter.write_str("Secret(hidden)")
    }
}

/// The pseudonym of an account: `HMAC-SHA256(secret, "<provider>:<sub>")`.
///
/// The same account always gets the same key, and the `sub` cannot be read
/// back from it without the secret. The `sub` is never stored.
#[must_use]
pub fn derive_voter_key(secret: &Secret, provider: Provider, sub: &str) -> Option<VoterKey> {
    let mut mac = Hmac::<Sha256>::new_from_slice(secret.as_bytes()).ok()?;
    mac.update(provider.prefix().as_bytes());
    mac.update(b":");
    mac.update(sub.as_bytes());
    VoterKey::from_hex(&hex::encode(mac.finalize().into_bytes()))
}

#[cfg(test)]
mod tests {
    use super::{Provider, Secret, derive_voter_key};

    fn secret() -> Secret {
        Secret::from_hex(&"00".repeat(32)).unwrap()
    }

    #[test]
    fn matches_the_prototype_for_google() {
        let key = derive_voter_key(&secret(), Provider::Google, "12345").unwrap();

        assert_eq!(key.as_str(), GOOGLE_REFERENCE);
    }

    #[test]
    fn matches_the_prototype_for_apple() {
        let key = derive_voter_key(&secret(), Provider::Apple, "12345").unwrap();

        assert_eq!(key.as_str(), APPLE_REFERENCE);
    }

    #[test]
    fn another_secret_gives_another_key() {
        let other = Secret::from_hex(&"11".repeat(32)).unwrap();

        assert_ne!(
            derive_voter_key(&secret(), Provider::Google, "12345"),
            derive_voter_key(&other, Provider::Google, "12345")
        );
    }

    #[test]
    fn a_secret_needs_at_least_32_bytes() {
        assert!(Secret::from_hex(&"00".repeat(31)).is_none());
        assert!(Secret::from_hex(&"00".repeat(32)).is_some());
    }

    #[test]
    fn a_secret_must_be_hex() {
        assert!(Secret::from_hex(&"zz".repeat(32)).is_none());
    }

    #[test]
    fn a_secret_keeps_its_bytes() {
        assert_eq!(secret().as_bytes(), [0_u8; 32]);
    }

    #[test]
    fn debug_never_shows_a_secret() {
        assert_eq!(format!("{:?}", secret()), "Secret(hidden)");
    }

    const GOOGLE_REFERENCE: &str =
        "6b6ec5d0e0bfd301c38a6d257757b843fa1b70793ad57b4e5c39fc606826d498";
    const APPLE_REFERENCE: &str =
        "d6f8c81947327faef14967f6c13e21b49e49b25326260e99d9e53e8a42cfd856";
}
