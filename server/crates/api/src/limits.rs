//! Keeps one client from flooding the server. Everything stays in memory for
//! one minute, and the tables hold keyed hashes: never an address.

use domain::ids::VoterKey;
use jiff::{SignedDuration, Timestamp};
use std::{
    collections::{HashMap, hash_map::RandomState},
    hash::{BuildHasher, Hash},
    net::IpAddr,
    sync::{Mutex, PoisonError},
};

const WINDOW_SECONDS: i64 = 60;
/// One sign-in takes two requests, and a carrier can put many phones behind
/// one address.
const SIGN_IN_REQUESTS: u32 = 60;
/// Above what the app sends, even with someone switching tabs in a hurry.
const VOTER_REQUESTS: u32 = 10;
/// One vote per round, and one more attempt after a lost answer.
const VOTE_REQUESTS: u32 = 2;
/// Bounds the memory: about 5 MB per table once full.
const MAX_CLIENTS: usize = 200_000;
const IPV6_HOST_BITS: u32 = 64;

/// Counts the requests of each client during the current minute.
pub struct RateLimiter {
    limit: u32,
    max_clients: usize,
    // Drawn at startup and never written anywhere, so a counted client cannot
    // be traced back to an address.
    hasher: RandomState,
    window: Mutex<Window>,
}

struct Window {
    started_at: Timestamp,
    requests: HashMap<u64, u32>,
}

impl RateLimiter {
    #[must_use]
    pub fn new(limit: u32, max_clients: usize) -> Self {
        Self {
            limit,
            max_clients,
            hasher: RandomState::new(),
            window: Mutex::new(Window {
                started_at: Timestamp::UNIX_EPOCH,
                requests: HashMap::new(),
            }),
        }
    }

    /// Counts a request and says whether it may go on. A full table refuses
    /// new clients until the minute ends, which keeps the memory bounded.
    /// A clock set back also starts a new minute: otherwise the minute would
    /// last until the clock caught up, and refuse everybody meanwhile.
    pub fn allows(&self, client: &impl Hash, now: Timestamp) -> bool {
        let key = self.hasher.hash_one(client);
        let mut window = self.window.lock().unwrap_or_else(PoisonError::into_inner);
        let elapsed = now.duration_since(window.started_at);
        if elapsed < SignedDuration::ZERO || elapsed >= SignedDuration::from_secs(WINDOW_SECONDS) {
            window.requests.clear();
            window.started_at = now;
        }
        if window.requests.len() >= self.max_clients && !window.requests.contains_key(&key) {
            return false;
        }
        let requests = window.requests.entry(key).or_insert(0);
        *requests = requests.saturating_add(1);
        *requests <= self.limit
    }
}

/// Who a sign-in request comes from, as far as a limit needs to know.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum Client {
    Ipv4(u32),
    /// One subscriber owns a whole /64, so it counts as one client.
    Ipv6Network(u64),
    /// Only reachable without Caddy in front, as in the tests.
    Unknown,
}

impl Client {
    /// Reads the `X-Forwarded-For` header. Caddy writes it and replaces what
    /// the client sent, so the last value is the only one to trust.
    #[must_use]
    pub fn from_forwarded_for(header: Option<&str>) -> Self {
        header
            .and_then(|value| value.rsplit(',').next())
            .and_then(|address| address.trim().parse::<IpAddr>().ok())
            .map_or(Self::Unknown, |address| match address.to_canonical() {
                IpAddr::V4(address) => Self::Ipv4(address.to_bits()),
                IpAddr::V6(address) => {
                    Self::Ipv6Network((address.to_bits() >> IPV6_HOST_BITS) as u64)
                }
            })
    }
}

/// The limits of the routes that write to the database.
pub struct Limits {
    sign_in: RateLimiter,
    voters: RateLimiter,
    votes: RateLimiter,
}

impl Limits {
    #[must_use]
    pub fn new() -> Self {
        Self {
            sign_in: RateLimiter::new(SIGN_IN_REQUESTS, MAX_CLIENTS),
            voters: RateLimiter::new(VOTER_REQUESTS, MAX_CLIENTS),
            votes: RateLimiter::new(VOTE_REQUESTS, MAX_CLIENTS),
        }
    }

    /// The sign-in routes are the only ones open without a session.
    pub fn allows_sign_in(&self, client: Client, now: Timestamp) -> bool {
        self.sign_in.allows(&client, now)
    }

    /// Every other route knows its voter, so no address is ever needed.
    pub fn allows_voter(&self, voter: &VoterKey, now: Timestamp) -> bool {
        self.voters.allows(&voter.as_str(), now)
    }

    /// Voting has its own count, on top of the one of the voter.
    pub fn allows_vote(&self, voter: &VoterKey, now: Timestamp) -> bool {
        self.votes.allows(&voter.as_str(), now)
    }
}

impl Default for Limits {
    fn default() -> Self {
        Self::new()
    }
}

#[cfg(test)]
mod tests {
    use super::{Client, Limits, RateLimiter};
    use domain::ids::VoterKey;
    use jiff::{SignedDuration, Timestamp};

    fn start() -> Timestamp {
        "2027-01-12T09:00:00Z".parse().unwrap()
    }

    fn later(seconds: i64) -> Timestamp {
        start() + SignedDuration::from_secs(seconds)
    }

    fn voter(digit: char) -> VoterKey {
        VoterKey::from_hex(&digit.to_string().repeat(64)).unwrap()
    }

    #[test]
    fn a_client_stops_right_after_the_limit() {
        let limiter = RateLimiter::new(2, 10);

        assert!(limiter.allows(&"a", start()));
        assert!(limiter.allows(&"a", start()));
        assert!(!limiter.allows(&"a", start()));
    }

    #[test]
    fn each_client_has_its_own_count() {
        let limiter = RateLimiter::new(1, 10);

        assert!(limiter.allows(&"a", start()));
        assert!(limiter.allows(&"b", start()));
        assert!(!limiter.allows(&"a", start()));
    }

    #[test]
    fn the_count_lasts_until_the_last_second_of_the_minute() {
        let limiter = RateLimiter::new(1, 10);
        assert!(limiter.allows(&"a", start()));

        assert!(!limiter.allows(&"a", later(59)));
    }

    #[test]
    fn a_new_minute_forgets_everybody() {
        let limiter = RateLimiter::new(1, 10);
        assert!(limiter.allows(&"a", start()));

        assert!(limiter.allows(&"a", later(60)));
        assert!(!limiter.allows(&"a", later(60)));
    }

    #[test]
    fn a_clock_set_back_starts_a_new_minute() {
        let limiter = RateLimiter::new(1, 10);
        assert!(limiter.allows(&"a", start()));

        assert!(limiter.allows(&"a", later(-3600)));
        assert!(!limiter.allows(&"a", later(-3600)));
    }

    #[test]
    fn the_minute_starts_with_the_first_request() {
        let limiter = RateLimiter::new(1, 10);
        assert!(limiter.allows(&"a", start()));
        assert!(limiter.allows(&"a", later(60)));

        assert!(!limiter.allows(&"a", later(119)));
        assert!(limiter.allows(&"a", later(120)));
    }

    #[test]
    fn a_full_table_refuses_newcomers_only() {
        let limiter = RateLimiter::new(5, 2);
        assert!(limiter.allows(&"a", start()));
        assert!(limiter.allows(&"b", start()));

        assert!(!limiter.allows(&"c", start()));
        assert!(limiter.allows(&"a", start()));
    }

    #[test]
    fn a_full_table_empties_with_the_minute() {
        let limiter = RateLimiter::new(5, 1);
        assert!(limiter.allows(&"a", start()));
        assert!(!limiter.allows(&"b", start()));

        assert!(limiter.allows(&"b", later(60)));
    }

    #[test]
    fn a_table_just_below_its_size_still_takes_a_client() {
        let limiter = RateLimiter::new(5, 2);
        assert!(limiter.allows(&"a", start()));

        assert!(limiter.allows(&"b", start()));
    }

    #[test]
    fn an_address_is_read_from_the_header() {
        assert_eq!(
            Client::from_forwarded_for(Some("203.0.113.7")),
            Client::Ipv4(0xCB00_7107)
        );
    }

    #[test]
    fn the_last_address_is_the_one_caddy_wrote() {
        assert_eq!(
            Client::from_forwarded_for(Some("1.1.1.1, 203.0.113.7")),
            Client::Ipv4(0xCB00_7107)
        );
    }

    #[test]
    fn a_whole_ipv6_network_counts_as_one_client() {
        let first = Client::from_forwarded_for(Some("2001:db8:1:2:aaaa::1"));
        let second = Client::from_forwarded_for(Some("2001:db8:1:2:bbbb::2"));
        let other = Client::from_forwarded_for(Some("2001:db8:1:3::1"));

        assert_eq!(first, Client::Ipv6Network(0x2001_0db8_0001_0002));
        assert_eq!(first, second);
        assert_ne!(first, other);
    }

    #[test]
    fn a_mapped_ipv4_address_is_the_same_client() {
        assert_eq!(
            Client::from_forwarded_for(Some("::ffff:203.0.113.7")),
            Client::from_forwarded_for(Some("203.0.113.7"))
        );
    }

    #[test]
    fn no_readable_address_means_an_unknown_client() {
        assert_eq!(Client::from_forwarded_for(None), Client::Unknown);
        assert_eq!(Client::from_forwarded_for(Some("n/a")), Client::Unknown);
    }

    #[test]
    fn sixty_sign_in_requests_are_allowed_per_address() {
        let limits = Limits::new();
        let client = Client::Ipv4(1);

        for _ in 0..60 {
            assert!(limits.allows_sign_in(client, start()));
        }
        assert!(!limits.allows_sign_in(client, start()));
        assert!(limits.allows_sign_in(Client::Ipv4(2), start()));
    }

    #[test]
    fn ten_requests_are_allowed_per_voter() {
        let limits = Limits::default();

        for _ in 0..10 {
            assert!(limits.allows_voter(&voter('a'), start()));
        }
        assert!(!limits.allows_voter(&voter('a'), start()));
        assert!(limits.allows_voter(&voter('b'), start()));
    }

    #[test]
    fn two_votes_are_allowed_per_voter() {
        let limits = Limits::default();

        for _ in 0..2 {
            assert!(limits.allows_vote(&voter('a'), start()));
        }
        assert!(!limits.allows_vote(&voter('a'), start()));
        assert!(limits.allows_vote(&voter('b'), start()));
    }

    #[test]
    fn a_vote_refused_for_its_count_leaves_the_other_routes_open() {
        let limits = Limits::default();
        for _ in 0..3 {
            limits.allows_vote(&voter('a'), start());
        }

        assert!(limits.allows_voter(&voter('a'), start()));
    }

    #[test]
    fn the_two_limits_do_not_share_their_count() {
        let limits = Limits::new();
        for _ in 0..10 {
            limits.allows_voter(&voter('a'), start());
        }

        assert!(limits.allows_sign_in(Client::Ipv4(1), start()));
    }
}
