/// A round of the daily vote.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Round {
    First,
    Second,
}

impl Round {
    /// The number stored in the database and sent by the app.
    #[must_use]
    pub const fn number(self) -> i16 {
        match self {
            Self::First => 1,
            Self::Second => 2,
        }
    }

    /// Reads a round number. Returns `None` for anything but 1 or 2.
    #[must_use]
    pub const fn from_number(number: i16) -> Option<Self> {
        match number {
            1 => Some(Self::First),
            2 => Some(Self::Second),
            _ => None,
        }
    }
}

#[cfg(test)]
mod tests {
    use super::Round;

    #[test]
    fn numbers_round_trip() {
        for round in [Round::First, Round::Second] {
            assert_eq!(Round::from_number(round.number()), Some(round));
        }
    }

    #[test]
    fn first_is_one_and_second_is_two() {
        assert_eq!(Round::First.number(), 1);
        assert_eq!(Round::Second.number(), 2);
    }

    #[test]
    fn rejects_other_numbers() {
        assert_eq!(Round::from_number(0), None);
        assert_eq!(Round::from_number(3), None);
    }
}
