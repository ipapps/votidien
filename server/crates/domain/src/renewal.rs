use jiff::{ToSpan, civil::Date};

/// A renewal stops this many days after the last direct vote.
const RENEWAL_DAYS: i64 = 7;

/// The last day a vote is renewed, counted from the last direct vote.
#[must_use]
pub fn renewal_ends_on(last_vote: Date) -> Date {
    last_vote + RENEWAL_DAYS.days()
}

#[cfg(test)]
mod tests {
    use super::renewal_ends_on;
    use jiff::civil;

    #[test]
    fn a_renewal_lasts_seven_days_after_the_last_vote() {
        let voted = civil::date(2027, 1, 12);

        assert_eq!(renewal_ends_on(voted), civil::date(2027, 1, 19));
    }
}
