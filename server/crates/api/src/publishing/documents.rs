//! The public JSON files. Each type here is one contract with the app.

use data::{candidates::CandidateListing, closing::ClosedRound};
use domain::{
    calendar::{Calendar, Phase, Reminder, ReminderKind, Status, paris_instant, utc_text},
    photo::PhotoFormat,
    round::Round,
    shift::{FlowShare, Loyalty},
    tally::{Blanks, Contender, Count, Duel, rank_voted},
};
use jiff::civil::{Date, Time};
use serde::Serialize;
use sha2::{Digest, Sha256};
use std::collections::BTreeMap;

/// The version of these files. It goes up when the app must be updated, so
/// that an old app asks for the update instead of misreading them.
const CONTRACT: u32 = 1;

fn clock_time(time: Time) -> String {
    time.strftime("%H:%M").to_string()
}

const fn reminder_name(kind: ReminderKind) -> &'static str {
    match kind {
        ReminderKind::VoteOpens => "vote_opens",
        ReminderKind::DuelOpens => "duel_opens",
        ReminderKind::FirstResults => "first_results",
        ReminderKind::DayResults => "day_results",
    }
}

const fn status_name(status: Status) -> &'static str {
    match status {
        Status::Active => "actif",
        Status::Silence => "silence",
        Status::Paused => "pause",
        Status::Finished => "termine",
    }
}

/// The name of a photo on the CDN. It follows the content, so a new photo
/// never gets confused with a cached one.
#[must_use]
pub fn photo_file(image: &[u8]) -> Option<String> {
    let format = PhotoFormat::detect(image)?;
    Some(format!(
        "{}.{}",
        hex::encode(Sha256::digest(image)),
        format.extension()
    ))
}

fn public_image(image: Option<&[u8]>) -> Option<String> {
    image
        .and_then(photo_file)
        .map(|file| format!("photos/{file}"))
}

#[derive(Debug, Serialize)]
pub struct Candidates {
    candidates: Vec<CandidateEntry>,
}

#[derive(Debug, Serialize)]
struct CandidateEntry {
    id: String,
    name: String,
    sex: String,
    birth_date: String,
    party: String,
    party_logo: Option<String>,
    photo: String,
    program_url: String,
    active: bool,
}

impl CandidateEntry {
    fn new(candidate: &CandidateListing) -> Option<Self> {
        Some(Self {
            id: candidate.record.id.as_str().to_owned(),
            name: candidate.record.name.clone(),
            sex: candidate.record.sex.clone(),
            birth_date: candidate.record.birth_date.to_string(),
            party: candidate.record.party.clone(),
            party_logo: public_image(candidate.logo.as_deref()),
            photo: public_image(candidate.photo.as_deref())?,
            program_url: candidate.record.program_url.clone(),
            active: candidate.active,
        })
    }
}

impl Candidates {
    /// The public list, or nothing as long as a candidate has no photo.
    #[must_use]
    pub fn new(listing: &[CandidateListing]) -> Option<Self> {
        let candidates = listing
            .iter()
            .map(CandidateEntry::new)
            .collect::<Option<Vec<_>>>()?;
        Some(Self { candidates })
    }
}

#[derive(Debug, Serialize)]
pub struct Today {
    contract: u32,
    day: String,
    status: &'static str,
    duel_only: bool,
    hours: HoursEntry,
    open_round: Option<OpenRoundEntry>,
    duel: Option<DuelEntry>,
    last_closure: Option<ClosureEntry>,
    reminders: Vec<ReminderEntry>,
}

/// A moment the phone rings by itself. It says nothing about any result.
#[derive(Debug, Serialize)]
struct ReminderEntry {
    at: String,
    kind: &'static str,
}

impl ReminderEntry {
    fn new(reminder: &Reminder) -> Self {
        Self {
            at: utc_text(reminder.at),
            kind: reminder_name(reminder.kind),
        }
    }
}

#[derive(Debug, Serialize)]
struct HoursEntry {
    opens: String,
    first_closes: String,
    second_closes: String,
}

#[derive(Debug, Serialize)]
struct OpenRoundEntry {
    round: i16,
    closes_at: String,
    closes_at_utc: Option<String>,
}

#[derive(Debug, Serialize)]
struct DuelEntry {
    first: String,
    second: String,
}

#[derive(Debug, Serialize)]
struct ClosureEntry {
    day: String,
    round: i16,
}

impl Today {
    #[must_use]
    pub fn new(
        phase: &Phase,
        calendar: &Calendar,
        duel: Option<&Duel>,
        last_closure: Option<&ClosedRound>,
    ) -> Self {
        let hours = calendar.hours;
        Self {
            contract: CONTRACT,
            day: phase.day.to_string(),
            status: status_name(phase.status),
            duel_only: phase.duel_only,
            hours: HoursEntry {
                opens: clock_time(hours.opens),
                first_closes: clock_time(hours.first_closes),
                second_closes: clock_time(hours.second_closes),
            },
            open_round: phase.open_round.map(|open| OpenRoundEntry {
                round: open.round.number(),
                closes_at: clock_time(open.closes_at),
                closes_at_utc: paris_instant(phase.day, open.closes_at).map(utc_text),
            }),
            duel: duel.map(|duel| DuelEntry {
                first: duel.first.as_str().to_owned(),
                second: duel.second.as_str().to_owned(),
            }),
            last_closure: last_closure.map(|closed| ClosureEntry {
                day: closed.day.to_string(),
                round: closed.round.number(),
            }),
            reminders: calendar
                .reminders_from(phase.day)
                .iter()
                .map(ReminderEntry::new)
                .collect(),
        }
    }
}

/// The participation of the open round, and never a score.
#[derive(Debug, Serialize)]
pub struct Live {
    day: String,
    round: Option<i16>,
    voters: i64,
}

impl Live {
    #[must_use]
    pub fn new(phase: &Phase, voters: i64) -> Self {
        Self {
            day: phase.day.to_string(),
            round: phase.open_round.map(|open| open.round.number()),
            voters,
        }
    }
}

/// A closed round. Its voters include the blank votes, which are counted
/// apart and never ranked: the shares are those of the votes for a candidate.
#[derive(Debug, Serialize)]
pub struct RoundResult {
    round: i16,
    direct_votes: i64,
    renewed_votes: i64,
    blank_votes: i64,
    ranking: Vec<Place>,
}

#[derive(Debug, Serialize)]
struct Place {
    candidate: String,
    votes: i64,
    share_tenths: i64,
}

impl RoundResult {
    #[must_use]
    pub fn new(round: Round, contenders: &[Contender], counts: &[Count], blanks: Blanks) -> Self {
        let direct: i64 = counts.iter().map(|count| count.direct).sum();
        let renewed: i64 = counts.iter().map(|count| count.renewed).sum();
        Self {
            round: round.number(),
            direct_votes: direct + blanks.direct,
            renewed_votes: renewed + blanks.renewed,
            blank_votes: blanks.total(),
            ranking: rank_voted(contenders, counts)
                .into_iter()
                .map(|ranked| Place {
                    candidate: ranked.candidate.as_str().to_owned(),
                    votes: ranked.votes,
                    share_tenths: ranked.share_tenths,
                })
                .collect(),
        }
    }
}

#[derive(Debug, Serialize)]
pub struct DayResult {
    day: String,
    winner: Option<String>,
    rounds: Vec<RoundResult>,
}

impl DayResult {
    /// The winner of a day is the first of its second round, once closed.
    #[must_use]
    pub fn new(day: Date, rounds: Vec<RoundResult>) -> Self {
        let winner = rounds
            .iter()
            .find(|result| result.round == Round::Second.number())
            .and_then(|result| result.ranking.first())
            .map(|place| place.candidate.clone());
        Self {
            day: day.to_string(),
            winner,
            rounds,
        }
    }
}

#[derive(Debug, Serialize)]
pub struct History {
    pub days: Vec<DayResult>,
}

/// The votes of one closed round, by candidate, and its blank votes.
#[derive(Debug, Serialize)]
pub struct RoundVotes {
    round: i16,
    votes: BTreeMap<String, i64>,
    blank: i64,
}

impl RoundVotes {
    #[must_use]
    pub fn new(round: Round, counts: &[Count], blanks: Blanks) -> Self {
        Self {
            round: round.number(),
            votes: counts
                .iter()
                .map(|count| (count.candidate.as_str().to_owned(), count.total()))
                .collect(),
            blank: blanks.total(),
        }
    }
}

/// `days/{jour}.json`: the end of each closed round, and nothing else. The app
/// rebuilds the ranking, and no time of vote ever leaves the server.
#[derive(Debug, Serialize)]
pub struct DayVotes {
    day: String,
    rounds: Vec<RoundVotes>,
}

impl DayVotes {
    #[must_use]
    pub fn new(day: Date, rounds: Vec<RoundVotes>) -> Self {
        Self {
            day: day.to_string(),
            rounds,
        }
    }
}

/// The three global shifts of one day. Each share comes with its number of
/// voters, so that a small group never passes for a large movement.
#[derive(Debug, Default, Serialize)]
pub struct Shifts {
    day: Option<String>,
    daily: Vec<FlowEntry>,
    transfers: Vec<FlowEntry>,
    loyalty: Vec<LoyaltyEntry>,
}

#[derive(Debug, Serialize)]
struct FlowEntry {
    from: String,
    to: String,
    voters: i64,
    share_tenths: i64,
}

#[derive(Debug, Serialize)]
struct LoyaltyEntry {
    candidate: String,
    loyal: i64,
    voters: i64,
    share_tenths: i64,
}

fn flow_entries(shares: &[FlowShare]) -> Vec<FlowEntry> {
    shares
        .iter()
        .map(|share| FlowEntry {
            from: share.flow.from.as_str().to_owned(),
            to: share.flow.to.as_str().to_owned(),
            voters: share.flow.voters,
            share_tenths: share.share_tenths,
        })
        .collect()
}

impl Shifts {
    #[must_use]
    pub fn new(
        day: Date,
        daily: &[FlowShare],
        transfers: &[FlowShare],
        loyalty: &[Loyalty],
    ) -> Self {
        Self {
            day: Some(day.to_string()),
            daily: flow_entries(daily),
            transfers: flow_entries(transfers),
            loyalty: loyalty
                .iter()
                .map(|entry| LoyaltyEntry {
                    candidate: entry.candidate.as_str().to_owned(),
                    loyal: entry.loyal,
                    voters: entry.voters,
                    share_tenths: entry.share_tenths(),
                })
                .collect(),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::{
        Candidates, DayResult, DayVotes, Live, RoundResult, RoundVotes, Shifts, Today, photo_file,
    };
    use crate::testing::{calendar, date, id, paris};
    use data::{
        candidates::{CandidateListing, CandidateRecord},
        closing::ClosedRound,
    };
    use domain::{
        round::Round,
        shift::{Flow, FlowShare, Loyalty},
        tally::{Blanks, Contender, Count, Duel},
    };
    use jiff::civil;
    use serde_json::{Value, json, to_value};

    const JPEG: &[u8] = &[0xFF, 0xD8, 0xFF, 0xE0];
    const PNG: &[u8] = b"\x89PNG\r\n\x1a\n";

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

    fn duel() -> Duel {
        Duel {
            first: id("a"),
            second: id("b"),
        }
    }

    const NO_BLANK: Blanks = Blanks {
        direct: 0,
        renewed: 0,
    };

    const fn blank(direct: i64, renewed: i64) -> Blanks {
        Blanks { direct, renewed }
    }

    fn today(month: i8, day: i8, hour: i8, paused: bool) -> Value {
        let phase = calendar().phase_at(paris(month, day, hour), paused);
        to_value(Today::new(&phase, &calendar(), None, None)).unwrap()
    }

    #[test]
    fn a_photo_is_named_after_its_content_and_its_format() {
        assert_eq!(
            photo_file(JPEG).as_deref(),
            Some("ba4f25bf16ba4be6bc7d3276fafeb67f9eb3c5df042bc3a405e1af15b921eed7.jpg")
        );
        assert_ne!(photo_file(&[0xFF, 0xD8, 0xFF, 0xE1]), photo_file(JPEG));
    }

    #[test]
    fn a_file_that_is_no_photo_has_no_name() {
        assert_eq!(photo_file(b"text"), None);
    }

    #[test]
    fn the_candidate_list_says_everything_the_app_shows() {
        let listing = [CandidateListing {
            record: CandidateRecord {
                id: id("a"),
                name: "Jeanne".to_owned(),
                sex: "F".to_owned(),
                birth_date: civil::date(1970, 3, 9),
                party: "Parti".to_owned(),
                program_url: "https://example.fr".to_owned(),
            },
            active: true,
            photo: Some(JPEG.to_vec()),
            logo: Some(PNG.to_vec()),
        }];

        let photo = format!("photos/{}", photo_file(JPEG).unwrap());
        let logo = format!("photos/{}", photo_file(PNG).unwrap());
        assert_eq!(
            to_value(Candidates::new(&listing).unwrap()).unwrap(),
            json!({"candidates": [{
                "id": "a",
                "name": "Jeanne",
                "sex": "F",
                "birth_date": "1970-03-09",
                "party": "Parti",
                "party_logo": logo,
                "photo": photo,
                "program_url": "https://example.fr",
                "active": true,
            }]})
        );
    }

    #[test]
    fn a_withdrawn_candidate_stays_listed() {
        let listing = [CandidateListing {
            record: CandidateRecord {
                id: id("a"),
                name: "Jeanne".to_owned(),
                sex: "F".to_owned(),
                birth_date: civil::date(1970, 3, 9),
                party: "Parti".to_owned(),
                program_url: "https://example.fr".to_owned(),
            },
            active: false,
            photo: Some(JPEG.to_vec()),
            logo: None,
        }];

        let document = to_value(Candidates::new(&listing).unwrap()).unwrap();

        assert_eq!(document["candidates"][0]["active"], json!(false));
        assert_eq!(document["candidates"][0]["party_logo"], Value::Null);
    }

    #[test]
    fn the_list_needs_a_photo_for_everyone() {
        let listing = |photo: Option<Vec<u8>>| {
            [CandidateListing {
                record: CandidateRecord {
                    id: id("a"),
                    name: "Jeanne".to_owned(),
                    sex: "F".to_owned(),
                    birth_date: civil::date(1970, 3, 9),
                    party: "Parti".to_owned(),
                    program_url: "https://example.fr".to_owned(),
                },
                active: true,
                photo,
                logo: None,
            }]
        };

        assert!(Candidates::new(&listing(None)).is_none());
        assert!(Candidates::new(&listing(Some(b"text".to_vec()))).is_none());
    }

    fn without_reminders(mut document: Value) -> Value {
        document.as_object_mut().unwrap().remove("reminders");
        document
    }

    #[test]
    fn today_lists_the_reminders_of_the_week() {
        let document = today(1, 12, 10, false);
        let reminders = document["reminders"].as_array().unwrap();

        assert_eq!(reminders.len(), 21);
        assert_eq!(
            reminders[0],
            json!({"at": "2027-01-12T07:00:00Z", "kind": "vote_opens"})
        );
        assert_eq!(
            reminders[1],
            json!({"at": "2027-01-12T17:00:00Z", "kind": "first_results"})
        );
        assert_eq!(
            reminders[2],
            json!({"at": "2027-01-12T19:00:00Z", "kind": "day_results"})
        );
    }

    #[test]
    fn the_days_between_the_rounds_announce_the_duel() {
        assert_eq!(
            today(4, 20, 10, false)["reminders"][0]["kind"],
            json!("duel_opens")
        );
    }

    #[test]
    fn no_reminder_rings_during_the_silence() {
        assert_eq!(
            today(4, 18, 10, false)["reminders"][0]["at"],
            json!("2027-04-19T06:00:00Z")
        );
        assert_eq!(today(5, 3, 10, false)["reminders"], json!([]));
    }

    #[test]
    fn today_describes_an_open_round() {
        assert_eq!(
            without_reminders(today(1, 12, 10, false)),
            json!({
                "contract": 1,
                "day": "2027-01-12",
                "status": "actif",
                "duel_only": false,
                "hours": {"opens": "08:00", "first_closes": "18:00", "second_closes": "20:00"},
                "open_round": {
                    "round": 1,
                    "closes_at": "18:00",
                    "closes_at_utc": "2027-01-12T17:00:00Z",
                },
                "duel": null,
                "last_closure": null,
            })
        );
    }

    #[test]
    fn today_gives_the_duel_and_the_last_closure() {
        let phase = calendar().phase_at(paris(1, 12, 19), false);
        let closed = ClosedRound {
            day: date(1, 12),
            round: Round::First,
        };

        let document = to_value(Today::new(
            &phase,
            &calendar(),
            Some(&duel()),
            Some(&closed),
        ))
        .unwrap();

        assert_eq!(document["open_round"]["round"], json!(2));
        assert_eq!(document["open_round"]["closes_at"], json!("20:00"));
        assert_eq!(document["duel"], json!({"first": "a", "second": "b"}));
        assert_eq!(
            document["last_closure"],
            json!({"day": "2027-01-12", "round": 1})
        );
    }

    #[test]
    fn each_status_has_the_name_the_app_expects() {
        assert_eq!(today(1, 12, 10, true)["status"], json!("pause"));
        assert_eq!(today(4, 16, 10, false)["status"], json!("silence"));
        assert_eq!(today(5, 3, 10, false)["status"], json!("termine"));
    }

    #[test]
    fn today_says_when_only_the_duel_remains() {
        assert_eq!(today(4, 20, 10, false)["duel_only"], json!(true));
    }

    #[test]
    fn live_gives_the_open_round() {
        let phase = calendar().phase_at(paris(1, 12, 10), false);

        assert_eq!(
            to_value(Live::new(&phase, 42)).unwrap(),
            json!({"day": "2027-01-12", "round": 1, "voters": 42})
        );
    }

    #[test]
    fn live_has_no_round_outside_the_hours() {
        let phase = calendar().phase_at(paris(1, 12, 21), false);

        assert_eq!(
            to_value(Live::new(&phase, 0)).unwrap(),
            json!({"day": "2027-01-12", "round": null, "voters": 0})
        );
    }

    #[test]
    fn a_round_gives_both_totals_and_the_ranking() {
        let result = RoundResult::new(
            Round::First,
            &[
                contender("a", 1970),
                contender("b", 1960),
                contender("c", 1950),
            ],
            &[count("a", 2, 1), count("b", 1, 0)],
            NO_BLANK,
        );

        assert_eq!(
            to_value(result).unwrap(),
            json!({
                "round": 1,
                "direct_votes": 3,
                "renewed_votes": 1,
                "blank_votes": 0,
                "ranking": [
                    {"candidate": "a", "votes": 3, "share_tenths": 750},
                    {"candidate": "b", "votes": 1, "share_tenths": 250},
                ],
            })
        );
    }

    #[test]
    fn a_day_has_no_winner_before_its_second_round() {
        let contenders = [contender("a", 1970)];
        let first = RoundResult::new(Round::First, &contenders, &[count("a", 1, 0)], NO_BLANK);

        let day = DayResult::new(date(1, 12), vec![first]);

        assert_eq!(day.winner, None);
    }

    #[test]
    fn the_first_of_the_second_round_wins_the_day() {
        let contenders = [contender("a", 1970), contender("b", 1970)];
        let first = RoundResult::new(
            Round::First,
            &contenders,
            &[count("a", 2, 0), count("b", 1, 0)],
            NO_BLANK,
        );
        let second = RoundResult::new(
            Round::Second,
            &contenders,
            &[count("a", 1, 0), count("b", 2, 0)],
            NO_BLANK,
        );

        let day = DayResult::new(date(1, 12), vec![first, second]);

        assert_eq!(day.winner.as_deref(), Some("b"));
    }

    #[test]
    fn nobody_wins_a_second_round_without_votes() {
        let day = DayResult::new(
            date(1, 12),
            vec![RoundResult::new(Round::Second, &[], &[], NO_BLANK)],
        );

        assert_eq!(day.winner, None);
    }

    #[test]
    fn the_file_of_a_day_gives_the_votes_of_each_round() {
        let counts = [
            Count {
                candidate: id("b"),
                direct: 1,
                renewed: 2,
            },
            Count {
                candidate: id("a"),
                direct: 4,
                renewed: 0,
            },
        ];
        let file = DayVotes::new(
            date(1, 12),
            vec![RoundVotes::new(Round::First, &counts, NO_BLANK)],
        );

        assert_eq!(
            to_value(file).unwrap(),
            json!({
                "day": "2027-01-12",
                "rounds": [{"round": 1, "votes": {"a": 4, "b": 3}, "blank": 0}],
            })
        );
    }

    #[test]
    fn the_file_of_a_day_gives_the_blanks_apart() {
        let file = DayVotes::new(
            date(1, 12),
            vec![RoundVotes::new(
                Round::Second,
                &[count("a", 2, 0)],
                blank(3, 2),
            )],
        );

        assert_eq!(
            to_value(file).unwrap(),
            json!({
                "day": "2027-01-12",
                "rounds": [{"round": 2, "votes": {"a": 2}, "blank": 5}],
            })
        );
    }

    #[test]
    fn blanks_count_among_the_voters_but_not_in_the_shares() {
        let result = RoundResult::new(
            Round::First,
            &[contender("a", 1970), contender("b", 1960)],
            &[count("a", 2, 1), count("b", 1, 0)],
            blank(5, 2),
        );

        assert_eq!(
            to_value(result).unwrap(),
            json!({
                "round": 1,
                "direct_votes": 8,
                "renewed_votes": 3,
                "blank_votes": 7,
                "ranking": [
                    {"candidate": "a", "votes": 3, "share_tenths": 750},
                    {"candidate": "b", "votes": 1, "share_tenths": 250},
                ],
            })
        );
    }

    #[test]
    fn a_blank_majority_never_wins_the_day() {
        let contenders = [contender("a", 1970), contender("b", 1970)];
        let second = RoundResult::new(Round::Second, &contenders, &[count("b", 1, 0)], blank(9, 0));

        let day = DayResult::new(date(1, 12), vec![second]);

        assert_eq!(day.winner.as_deref(), Some("b"));
    }

    #[test]
    fn a_duel_of_blank_votes_has_no_winner() {
        let second = RoundResult::new(Round::Second, &[contender("a", 1970)], &[], blank(2, 1));

        assert_eq!(second.ranking.len(), 0);
        assert_eq!(second.blank_votes, 3);
        assert_eq!(DayResult::new(date(1, 12), vec![second]).winner, None);
    }

    #[test]
    fn shifts_keep_each_number_of_voters_with_its_share() {
        let share = |from: &str, to: &str, voters, share_tenths| FlowShare {
            flow: Flow {
                from: id(from),
                to: id(to),
                voters,
            },
            share_tenths,
        };
        let loyalty = Loyalty {
            candidate: id("a"),
            loyal: 3,
            voters: 4,
        };

        let document = Shifts::new(
            date(1, 12),
            &[share("a", "b", 1, 100)],
            &[share("c", "a", 3, 300)],
            &[loyalty],
        );

        assert_eq!(
            to_value(document).unwrap(),
            json!({
                "day": "2027-01-12",
                "daily": [{"from": "a", "to": "b", "voters": 1, "share_tenths": 100}],
                "transfers": [{"from": "c", "to": "a", "voters": 3, "share_tenths": 300}],
                "loyalty": [{"candidate": "a", "loyal": 3, "voters": 4, "share_tenths": 750}],
            })
        );
    }

    #[test]
    fn empty_shifts_are_a_valid_file() {
        assert_eq!(
            to_value(Shifts::default()).unwrap(),
            json!({"day": null, "daily": [], "transfers": [], "loyalty": []})
        );
    }
}
