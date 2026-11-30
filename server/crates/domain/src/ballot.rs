use crate::{calendar::Phase, ids::CandidateId, round::Round, tally::Duel};

/// What a voter puts in the ballot box: a candidate, or a blank vote.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Choice {
    Candidate(CandidateId),
    Blank,
}

impl Choice {
    /// The candidate chosen, or `None` for a blank vote.
    #[must_use]
    pub const fn candidate(&self) -> Option<&CandidateId> {
        match self {
            Self::Candidate(candidate) => Some(candidate),
            Self::Blank => None,
        }
    }
}

/// Why a vote is refused.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Refusal {
    RoundClosed,
    UnknownCandidate,
    NotInDuel,
}

/// Checks that a vote may be cast right now. The blank vote is on the ballot
/// of every open round.
///
/// # Errors
///
/// Returns the reason when the round is not open or the candidate cannot
/// receive votes in this round.
pub fn check(
    phase: &Phase,
    round: Round,
    choice: &Choice,
    active: &[CandidateId],
    duel: Option<&Duel>,
) -> Result<(), Refusal> {
    if phase.open_round.map(|open| open.round) != Some(round) {
        return Err(Refusal::RoundClosed);
    }
    let Choice::Candidate(candidate) = choice else {
        return Ok(());
    };
    if !active.contains(candidate) {
        return Err(Refusal::UnknownCandidate);
    }
    match round {
        Round::First => Ok(()),
        Round::Second if duel.is_some_and(|duel| duel.contains(candidate)) => Ok(()),
        Round::Second => Err(Refusal::NotInDuel),
    }
}

#[cfg(test)]
mod tests {
    use super::{Choice, Refusal, check};
    use crate::{
        calendar::{OpenRound, Phase, Status},
        ids::CandidateId,
        round::Round,
        tally::Duel,
    };
    use jiff::civil;

    fn phase(open: Option<Round>) -> Phase {
        Phase {
            day: civil::date(2027, 1, 12),
            status: Status::Active,
            duel_only: false,
            open_round: open.map(|round| OpenRound {
                round,
                closes_at: civil::time(18, 0, 0, 0),
            }),
        }
    }

    fn id(value: &str) -> CandidateId {
        CandidateId::new(value)
    }

    fn choice(value: &str) -> Choice {
        Choice::Candidate(id(value))
    }

    fn duel() -> Duel {
        Duel {
            first: id("a"),
            second: id("b"),
        }
    }

    fn active() -> Vec<CandidateId> {
        vec![id("a"), id("b"), id("c")]
    }

    #[test]
    fn accepts_an_active_candidate_in_the_first_round() {
        let result = check(
            &phase(Some(Round::First)),
            Round::First,
            &choice("c"),
            &active(),
            None,
        );

        assert_eq!(result, Ok(()));
    }

    #[test]
    fn accepts_a_duel_candidate_in_the_second_round() {
        let result = check(
            &phase(Some(Round::Second)),
            Round::Second,
            &choice("a"),
            &active(),
            Some(&duel()),
        );

        assert_eq!(result, Ok(()));
    }

    #[test]
    fn refuses_when_nothing_is_open() {
        let result = check(&phase(None), Round::First, &choice("a"), &active(), None);

        assert_eq!(result, Err(Refusal::RoundClosed));
    }

    #[test]
    fn refuses_a_vote_for_the_other_round() {
        let result = check(
            &phase(Some(Round::Second)),
            Round::First,
            &choice("a"),
            &active(),
            Some(&duel()),
        );

        assert_eq!(result, Err(Refusal::RoundClosed));
    }

    #[test]
    fn refuses_an_unknown_candidate() {
        let result = check(
            &phase(Some(Round::First)),
            Round::First,
            &choice("nobody"),
            &active(),
            None,
        );

        assert_eq!(result, Err(Refusal::UnknownCandidate));
    }

    #[test]
    fn refuses_a_candidate_outside_the_duel() {
        let result = check(
            &phase(Some(Round::Second)),
            Round::Second,
            &choice("c"),
            &active(),
            Some(&duel()),
        );

        assert_eq!(result, Err(Refusal::NotInDuel));
    }

    #[test]
    fn refuses_the_second_round_without_a_duel() {
        let result = check(
            &phase(Some(Round::Second)),
            Round::Second,
            &choice("a"),
            &active(),
            None,
        );

        assert_eq!(result, Err(Refusal::NotInDuel));
    }

    #[test]
    fn accepts_a_blank_vote_in_the_first_round() {
        let result = check(
            &phase(Some(Round::First)),
            Round::First,
            &Choice::Blank,
            &active(),
            None,
        );

        assert_eq!(result, Ok(()));
    }

    #[test]
    fn accepts_a_blank_vote_in_the_second_round() {
        let result = check(
            &phase(Some(Round::Second)),
            Round::Second,
            &Choice::Blank,
            &active(),
            Some(&duel()),
        );

        assert_eq!(result, Ok(()));
    }

    #[test]
    fn a_blank_vote_needs_no_duel_and_no_candidate() {
        let result = check(
            &phase(Some(Round::Second)),
            Round::Second,
            &Choice::Blank,
            &[],
            None,
        );

        assert_eq!(result, Ok(()));
    }

    #[test]
    fn refuses_a_blank_vote_when_nothing_is_open() {
        let result = check(&phase(None), Round::First, &Choice::Blank, &active(), None);

        assert_eq!(result, Err(Refusal::RoundClosed));
    }

    #[test]
    fn refuses_a_blank_vote_for_the_other_round() {
        let result = check(
            &phase(Some(Round::First)),
            Round::Second,
            &Choice::Blank,
            &active(),
            Some(&duel()),
        );

        assert_eq!(result, Err(Refusal::RoundClosed));
    }

    #[test]
    fn only_a_candidate_choice_names_a_candidate() {
        assert_eq!(choice("a").candidate(), Some(&id("a")));
        assert_eq!(Choice::Blank.candidate(), None);
    }
}
