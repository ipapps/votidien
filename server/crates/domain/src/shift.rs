use crate::{ids::CandidateId, tally::share_tenths};

/// The voters who went from one candidate to another.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Flow {
    pub from: CandidateId,
    pub to: CandidateId,
    pub voters: i64,
}

/// A flow, with its share of the voters who left from the same candidate.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FlowShare {
    pub flow: Flow,
    pub share_tenths: i64,
}

/// Turns flows into shares. Every flow is kept, however small.
#[must_use]
pub fn flow_shares(flows: &[Flow]) -> Vec<FlowShare> {
    flows
        .iter()
        .map(|flow| {
            let leaving = flows
                .iter()
                .filter(|other| other.from == flow.from)
                .map(|other| other.voters)
                .sum();
            FlowShare {
                flow: flow.clone(),
                share_tenths: share_tenths(flow.voters, leaving),
            }
        })
        .collect()
}

/// The voters of a candidate who never chose anyone else.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Loyalty {
    pub candidate: CandidateId,
    pub loyal: i64,
    pub voters: i64,
}

impl Loyalty {
    #[must_use]
    pub const fn share_tenths(&self) -> i64 {
        share_tenths(self.loyal, self.voters)
    }
}

#[cfg(test)]
mod tests {
    use super::{Flow, Loyalty, flow_shares};
    use crate::ids::CandidateId;

    fn flow(from: &str, to: &str, voters: i64) -> Flow {
        Flow {
            from: CandidateId::new(from),
            to: CandidateId::new(to),
            voters,
        }
    }

    #[test]
    fn a_share_is_relative_to_the_starting_candidate() {
        let shares = flow_shares(&[flow("a", "a", 3), flow("a", "b", 1), flow("c", "b", 6)]);

        assert_eq!(shares[0].share_tenths, 750);
        assert_eq!(shares[1].share_tenths, 250);
        assert_eq!(shares[2].share_tenths, 1000);
    }

    #[test]
    fn every_flow_is_kept_however_small() {
        let shares = flow_shares(&[flow("a", "b", 1)]);

        assert_eq!(shares[0].flow, flow("a", "b", 1));
    }

    #[test]
    fn loyalty_is_a_share_of_the_candidate_voters() {
        let loyalty = Loyalty {
            candidate: CandidateId::new("a"),
            loyal: 16,
            voters: 25,
        };

        assert_eq!(loyalty.share_tenths(), 640);
    }
}
