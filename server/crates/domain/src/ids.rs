use std::fmt;

/// Identifier of a candidate. It never changes, even if the candidate withdraws.
#[derive(Debug, Clone, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub struct CandidateId(String);

impl CandidateId {
    #[must_use]
    pub fn new(id: impl Into<String>) -> Self {
        Self(id.into())
    }

    #[must_use]
    pub fn as_str(&self) -> &str {
        &self.0
    }
}

/// Pseudonym of a voter: the hex HMAC of their Google or Apple `sub`.
///
/// `Debug` hides the value so that it can never reach a log.
#[derive(Clone, PartialEq, Eq)]
pub struct VoterKey(String);

impl VoterKey {
    const LENGTH: usize = 64;

    /// Reads a key. Returns `None` unless it is 64 lowercase hex characters.
    #[must_use]
    pub fn from_hex(value: &str) -> Option<Self> {
        let is_hex = |c: char| c.is_ascii_digit() || ('a'..='f').contains(&c);
        (value.len() == Self::LENGTH && value.chars().all(is_hex)).then(|| Self(value.to_owned()))
    }

    #[must_use]
    pub fn as_str(&self) -> &str {
        &self.0
    }
}

impl fmt::Debug for VoterKey {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        formatter.write_str("VoterKey(hidden)")
    }
}

#[cfg(test)]
mod tests {
    use super::{CandidateId, VoterKey};

    #[test]
    fn a_candidate_id_keeps_its_value() {
        assert_eq!(CandidateId::new("cand-01").as_str(), "cand-01");
    }

    #[test]
    fn a_voter_key_is_64_lowercase_hex_characters() {
        let hex = "0123456789abcdef".repeat(4);

        assert_eq!(VoterKey::from_hex(&hex).unwrap().as_str(), hex);
    }

    #[test]
    fn rejects_a_key_of_the_wrong_length() {
        assert!(VoterKey::from_hex(&"a".repeat(63)).is_none());
        assert!(VoterKey::from_hex(&"a".repeat(65)).is_none());
    }

    #[test]
    fn rejects_a_key_with_other_characters() {
        assert!(VoterKey::from_hex(&"g".repeat(64)).is_none());
        assert!(VoterKey::from_hex(&"A".repeat(64)).is_none());
    }

    #[test]
    fn debug_never_shows_the_key() {
        let key = VoterKey::from_hex(&"a".repeat(64)).unwrap();

        assert_eq!(format!("{key:?}"), "VoterKey(hidden)");
    }
}
