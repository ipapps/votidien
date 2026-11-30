use crate::ids::CandidateId;
use jiff::civil::Date;
use std::cmp::Reverse;

/// The facts about a candidate that decide a ranking.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Contender {
    pub id: CandidateId,
    pub name: String,
    pub birth_date: Date,
}

/// The votes a candidate received in one round.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Count {
    pub candidate: CandidateId,
    pub direct: i64,
    pub renewed: i64,
}

impl Count {
    #[must_use]
    pub const fn total(&self) -> i64 {
        self.direct + self.renewed
    }
}

/// The blank votes of one round. They count among the voters, but never in a
/// ranking, a share or a duel, like in the real election.
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq)]
pub struct Blanks {
    pub direct: i64,
    pub renewed: i64,
}

impl Blanks {
    #[must_use]
    pub const fn total(&self) -> i64 {
        self.direct + self.renewed
    }
}

/// One line of a round's result.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Ranked {
    pub candidate: CandidateId,
    pub votes: i64,
    pub share_tenths: i64,
}

/// `part` as tenths of a percent of `whole`, rounded: 314 means 31.4 %.
#[must_use]
pub const fn share_tenths(part: i64, whole: i64) -> i64 {
    if whole == 0 {
        0
    } else {
        (part * 1000 + whole / 2) / whole
    }
}

/// Ranks every contender. Ties go to the oldest, then to the first name
/// alphabetically, so that a ranking always has a single answer.
#[must_use]
pub fn rank(contenders: &[Contender], counts: &[Count]) -> Vec<Ranked> {
    let votes_of = |contender: &Contender| {
        counts
            .iter()
            .find(|count| count.candidate == contender.id)
            .map_or(0, Count::total)
    };
    let whole = contenders.iter().map(votes_of).sum();

    let mut ordered: Vec<&Contender> = contenders.iter().collect();
    ordered.sort_by_key(|contender| {
        (
            Reverse(votes_of(contender)),
            contender.birth_date,
            &contender.name,
        )
    });
    ordered
        .into_iter()
        .map(|contender| {
            let votes = votes_of(contender);
            Ranked {
                candidate: contender.id.clone(),
                votes,
                share_tenths: share_tenths(votes, whole),
            }
        })
        .collect()
}

/// Ranks a closed round: only the candidates who received a vote appear, so
/// that someone who joined or left later stays out of that day.
#[must_use]
pub fn rank_voted(contenders: &[Contender], counts: &[Count]) -> Vec<Ranked> {
    let voted: Vec<Contender> = contenders
        .iter()
        .filter(|contender| counts.iter().any(|count| count.candidate == contender.id))
        .cloned()
        .collect();
    rank(&voted, counts)
}

/// The two candidates of a second round.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Duel {
    pub first: CandidateId,
    pub second: CandidateId,
}

impl Duel {
    /// The first two of a ranking, or `None` with fewer than two candidates.
    #[must_use]
    pub fn from_ranking(ranking: &[Ranked]) -> Option<Self> {
        match ranking {
            [first, second, ..] => Some(Self {
                first: first.candidate.clone(),
                second: second.candidate.clone(),
            }),
            _ => None,
        }
    }

    #[must_use]
    pub fn contains(&self, candidate: &CandidateId) -> bool {
        self.first == *candidate || self.second == *candidate
    }
}

#[cfg(test)]
mod tests {
    use super::{Blanks, Contender, Count, Duel, Ranked, rank, rank_voted, share_tenths};
    use crate::ids::CandidateId;
    use jiff::civil;

    fn id(value: &str) -> CandidateId {
        CandidateId::new(value)
    }

    fn contender(value: &str, born: i16) -> Contender {
        Contender {
            id: id(value),
            name: value.to_owned(),
            birth_date: civil::date(born, 1, 1),
        }
    }

    fn count(value: &str, direct: i64, renewed: i64) -> Count {
        Count {
            candidate: id(value),
            direct,
            renewed,
        }
    }

    fn order(ranking: &[Ranked]) -> Vec<&str> {
        ranking.iter().map(|line| line.candidate.as_str()).collect()
    }

    #[test]
    fn a_count_adds_direct_and_renewed_votes() {
        assert_eq!(count("a", 3, 4).total(), 7);
    }

    #[test]
    fn blanks_add_direct_and_renewed_votes() {
        let blanks = Blanks {
            direct: 3,
            renewed: 4,
        };

        assert_eq!(blanks.total(), 7);
        assert_eq!(Blanks::default().total(), 0);
    }

    #[test]
    fn a_share_is_rounded_to_the_nearest_tenth() {
        assert_eq!(share_tenths(1, 3), 333);
        assert_eq!(share_tenths(2, 3), 667);
        assert_eq!(share_tenths(1, 8), 125);
    }

    #[test]
    fn the_share_of_nothing_is_zero() {
        assert_eq!(share_tenths(0, 0), 0);
    }

    #[test]
    fn the_most_voted_comes_first() {
        let ranking = rank(
            &[contender("a", 1970), contender("b", 1970)],
            &[count("a", 1, 0), count("b", 2, 0)],
        );

        assert_eq!(order(&ranking), ["b", "a"]);
    }

    #[test]
    fn renewed_votes_count_in_the_ranking() {
        let ranking = rank(
            &[contender("a", 1970), contender("b", 1970)],
            &[count("a", 2, 0), count("b", 1, 2)],
        );

        assert_eq!(order(&ranking), ["b", "a"]);
        assert_eq!(ranking[0].votes, 3);
    }

    #[test]
    fn the_oldest_wins_a_tie() {
        let ranking = rank(
            &[contender("young", 1980), contender("old", 1950)],
            &[count("young", 5, 0), count("old", 5, 0)],
        );

        assert_eq!(order(&ranking), ["old", "young"]);
    }

    #[test]
    fn the_alphabet_settles_a_shared_birth_date() {
        let ranking = rank(
            &[contender("zoe", 1970), contender("anna", 1970)],
            &[count("zoe", 5, 0), count("anna", 5, 0)],
        );

        assert_eq!(order(&ranking), ["anna", "zoe"]);
    }

    #[test]
    fn a_candidate_without_votes_still_appears_at_zero() {
        let ranking = rank(
            &[contender("a", 1970), contender("b", 1960)],
            &[count("a", 4, 0)],
        );

        assert_eq!(order(&ranking), ["a", "b"]);
        assert_eq!(ranking[1].votes, 0);
        assert_eq!(ranking[1].share_tenths, 0);
    }

    #[test]
    fn shares_are_computed_on_all_contenders() {
        let ranking = rank(
            &[contender("a", 1970), contender("b", 1960)],
            &[count("a", 3, 0), count("b", 1, 0)],
        );

        assert_eq!(ranking[0].share_tenths, 750);
        assert_eq!(ranking[1].share_tenths, 250);
    }

    #[test]
    fn votes_for_a_withdrawn_candidate_are_left_out() {
        let ranking = rank(
            &[contender("a", 1970)],
            &[count("a", 1, 0), count("gone", 9, 0)],
        );

        assert_eq!(ranking[0].share_tenths, 1000);
    }

    #[test]
    fn a_closed_round_leaves_out_the_candidates_without_a_vote() {
        let ranking = rank_voted(
            &[
                contender("a", 1970),
                contender("b", 1970),
                contender("c", 1960),
            ],
            &[count("a", 1, 0), count("c", 1, 2)],
        );

        assert_eq!(
            ranking,
            [
                Ranked {
                    candidate: id("c"),
                    votes: 3,
                    share_tenths: 750,
                },
                Ranked {
                    candidate: id("a"),
                    votes: 1,
                    share_tenths: 250,
                },
            ]
        );
    }

    #[test]
    fn the_duel_is_made_of_the_first_two() {
        let ranking = rank(
            &[
                contender("a", 1970),
                contender("b", 1970),
                contender("c", 1970),
            ],
            &[count("a", 1, 0), count("b", 3, 0), count("c", 2, 0)],
        );

        assert_eq!(
            Duel::from_ranking(&ranking),
            Some(Duel {
                first: id("b"),
                second: id("c"),
            })
        );
    }

    #[test]
    fn there_is_no_duel_with_a_single_candidate() {
        let ranking = rank(&[contender("a", 1970)], &[]);

        assert_eq!(Duel::from_ranking(&ranking), None);
    }

    #[test]
    fn a_duel_contains_only_its_two_candidates() {
        let duel = Duel {
            first: id("a"),
            second: id("b"),
        };

        assert!(duel.contains(&id("a")));
        assert!(duel.contains(&id("b")));
        assert!(!duel.contains(&id("c")));
    }
}
