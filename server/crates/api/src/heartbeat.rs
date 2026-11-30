//! Remembers when the scheduled tasks last went through, so that the health
//! probe sees closures or publications that stopped, and not only a database
//! that stopped answering.

use jiff::{SignedDuration, Timestamp};
use std::sync::atomic::{AtomicI64, Ordering};

/// How long the tasks may fail before the health probe says so: four times the
/// period of the live file, so one slow pass is not an outage.
pub const STALE_AFTER: SignedDuration = SignedDuration::from_secs(120);

/// The instant of the last pass that closed and published without an error.
#[derive(Debug)]
pub struct Heartbeat {
    last_millis: AtomicI64,
}

impl Heartbeat {
    /// Starts as if a pass had just gone through, so a fresh server is healthy
    /// for the time its first pass takes.
    #[must_use]
    pub fn new(now: Timestamp) -> Self {
        Self {
            last_millis: AtomicI64::new(now.as_millisecond()),
        }
    }

    /// Records a pass that went through.
    pub fn beat(&self, now: Timestamp) {
        self.last_millis
            .store(now.as_millisecond(), Ordering::Relaxed);
    }

    /// True once no pass has gone through for longer than `STALE_AFTER`.
    #[must_use]
    pub fn is_stale(&self, now: Timestamp) -> bool {
        i128::from(now.as_millisecond() - self.last_millis.load(Ordering::Relaxed))
            > STALE_AFTER.as_millis()
    }
}

#[cfg(test)]
mod tests {
    use super::{Heartbeat, STALE_AFTER};
    use jiff::{SignedDuration, Timestamp};

    fn start() -> Timestamp {
        Timestamp::from_second(1_800_000_000).unwrap()
    }

    #[test]
    fn a_new_heartbeat_is_fresh() {
        assert!(!Heartbeat::new(start()).is_stale(start()));
    }

    #[test]
    fn it_stays_fresh_up_to_the_limit() {
        let heartbeat = Heartbeat::new(start());

        assert!(!heartbeat.is_stale(start() + STALE_AFTER));
    }

    #[test]
    fn it_goes_stale_just_after_the_limit() {
        let heartbeat = Heartbeat::new(start());

        assert!(heartbeat.is_stale(start() + STALE_AFTER + SignedDuration::from_millis(1)));
    }

    #[test]
    fn a_beat_makes_it_fresh_again() {
        let heartbeat = Heartbeat::new(start());
        let later = start() + SignedDuration::from_mins(10);

        heartbeat.beat(later);

        assert!(!heartbeat.is_stale(later + STALE_AFTER));
        assert!(heartbeat.is_stale(later + STALE_AFTER + SignedDuration::from_millis(1)));
    }
}
