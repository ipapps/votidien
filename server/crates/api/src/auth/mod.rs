//! Who is voting: the Google or Apple token, the proof of the device or of the
//! browser, and the session.

pub mod attestation;
pub mod identity;
pub mod play_integrity;
pub mod session;
pub mod turnstile;

use sha2::{Digest, Sha256};

/// Why a login is refused.
#[derive(Debug, Clone, Copy, PartialEq, Eq, thiserror::Error)]
pub enum AuthFailure {
    #[error("invalid identity token")]
    InvalidToken,
    #[error("invalid device proof")]
    InvalidProof,
    #[error("a verification service is unavailable")]
    Unavailable,
}

/// The value a proof must carry. It ties the proof to this challenge
/// and to this identity token, so that neither can be replayed with another.
#[must_use]
pub fn attestation_nonce(challenge: &str, id_token: &str) -> String {
    let mut hash = Sha256::new();
    hash.update(challenge.as_bytes());
    hash.update(b":");
    hash.update(id_token.as_bytes());
    hex::encode(hash.finalize())
}

#[cfg(test)]
mod tests {
    use super::attestation_nonce;

    #[test]
    fn the_nonce_is_the_hash_of_the_challenge_and_the_token() {
        // printf 'abc:token' | shasum -a 256
        assert_eq!(attestation_nonce("abc", "token"), NONCE_REFERENCE);
    }

    #[test]
    fn the_nonce_changes_with_each_input() {
        let nonce = attestation_nonce("abc", "token");

        assert_ne!(nonce, attestation_nonce("abd", "token"));
        assert_ne!(nonce, attestation_nonce("abc", "tokem"));
    }

    const NONCE_REFERENCE: &str =
        "f5c8a60746e6b0db84ebf8fdad53bcf223ae9663ccac53422156a547f86c2027";
}
