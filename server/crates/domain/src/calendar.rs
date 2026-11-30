use crate::round::Round;
use jiff::{
    Timestamp, ToSpan,
    civil::{Date, Time},
    tz::{self, AmbiguousOffset, TimeZone},
};

/// The time zone of every vote, built into the binary at compile time, so that
/// it never depends on the time zones of the system.
static PARIS: TimeZone = tz::get!("Europe/Paris");

/// Each real round silences the app on the Friday, Saturday and Sunday.
const SILENT_DAYS_BEFORE_SCRUTIN: i32 = 2;
/// A phone only gets the reminders of the days to come. Without an opening of
/// the app they stop after a week.
const REMINDER_DAYS: i64 = 7;

/// The daily voting hours, in Paris time.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Hours {
    pub opens: Time,
    pub first_closes: Time,
    pub second_closes: Time,
}

/// What the app may do on a given day.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Status {
    Active,
    Silence,
    Paused,
    Finished,
}

/// The round currently accepting votes.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct OpenRound {
    pub round: Round,
    pub closes_at: Time,
}

/// Where the app stands at one instant.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Phase {
    pub day: Date,
    pub status: Status,
    pub duel_only: bool,
    pub open_round: Option<OpenRound>,
}

/// What a reminder announces.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ReminderKind {
    VoteOpens,
    DuelOpens,
    FirstResults,
    DayResults,
}

/// A moment a phone may ring, computed here so that it never rings on a day
/// of silence.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Reminder {
    pub at: Timestamp,
    pub kind: ReminderKind,
}

/// The dates of the real election and the daily hours.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Calendar {
    pub first_round: Date,
    pub second_round: Date,
    pub hours: Hours,
}

impl Calendar {
    #[must_use]
    pub fn phase_at(&self, now: Timestamp, paused: bool) -> Phase {
        let local = PARIS.to_datetime(now);
        let day = local.date();
        let status = self.status_on(day, paused);
        let duel_only = self.is_between_rounds(day);
        let open_round = if status == Status::Active {
            self.round_open_at(duel_only, local.time())
        } else {
            None
        };
        Phase {
            day,
            status,
            duel_only,
            open_round,
        }
    }

    /// True after the real first round, when only the two finalists remain.
    #[must_use]
    pub fn is_between_rounds(&self, day: Date) -> bool {
        day > self.first_round && day < self.second_round
    }

    /// The rounds of `day` that must be closed by `now`, in closing order.
    #[must_use]
    pub fn rounds_due(&self, day: Date, now: Timestamp) -> Vec<Round> {
        if self.status_on(day, false) != Status::Active {
            return Vec::new();
        }
        let local = PARIS.to_datetime(now);
        let today = local.date();
        if day > today {
            return Vec::new();
        }
        let is_closed = |closes: Time| day < today || local.time() >= closes;

        let mut due = Vec::new();
        if !self.is_between_rounds(day) && is_closed(self.hours.first_closes) {
            due.push(Round::First);
        }
        if is_closed(self.hours.second_closes) {
            due.push(Round::Second);
        }
        due
    }

    /// The reminders of the week starting on `from`, oldest first. Only days
    /// with a vote have some: never the silence, nor after the election.
    #[must_use]
    pub fn reminders_from(&self, from: Date) -> Vec<Reminder> {
        (0..REMINDER_DAYS)
            .map(|offset| from + offset.days())
            .filter(|day| self.status_on(*day, false) == Status::Active)
            .flat_map(|day| self.reminders_of(day))
            .collect()
    }

    /// When a renewal ending on `day` is over: after that day's last closing.
    #[must_use]
    pub fn renewal_finished_at(&self, day: Date) -> Option<Timestamp> {
        paris_instant(day, self.hours.second_closes)
    }

    fn reminders_of(&self, day: Date) -> Vec<Reminder> {
        let hours = self.hours;
        let moments = if self.is_between_rounds(day) {
            vec![
                (hours.opens, ReminderKind::DuelOpens),
                (hours.second_closes, ReminderKind::DayResults),
            ]
        } else {
            vec![
                (hours.opens, ReminderKind::VoteOpens),
                (hours.first_closes, ReminderKind::FirstResults),
                (hours.second_closes, ReminderKind::DayResults),
            ]
        };
        moments
            .into_iter()
            .filter_map(|(time, kind)| paris_instant(day, time).map(|at| Reminder { at, kind }))
            .collect()
    }

    fn status_on(&self, day: Date, paused: bool) -> Status {
        if day > self.second_round {
            Status::Finished
        } else if self.is_silent(day) {
            Status::Silence
        } else if paused {
            Status::Paused
        } else {
            Status::Active
        }
    }

    fn is_silent(&self, day: Date) -> bool {
        [self.first_round, self.second_round]
            .iter()
            .any(|scrutin| (0..=SILENT_DAYS_BEFORE_SCRUTIN).contains(&(*scrutin - day).get_days()))
    }

    fn round_open_at(&self, duel_only: bool, time: Time) -> Option<OpenRound> {
        let hours = self.hours;
        if time < hours.opens || time >= hours.second_closes {
            None
        } else if duel_only || time >= hours.first_closes {
            Some(OpenRound {
                round: Round::Second,
                closes_at: hours.second_closes,
            })
        } else {
            Some(OpenRound {
                round: Round::First,
                closes_at: hours.first_closes,
            })
        }
    }
}

/// The instant of a Paris time, or nothing for a time the clock change skips.
/// A time the clock change repeats is its first occurrence.
#[must_use]
pub fn paris_instant(day: Date, time: Time) -> Option<Timestamp> {
    let local = PARIS.to_ambiguous_timestamp(day.to_datetime(time));
    let skipped = matches!(local.offset(), AmbiguousOffset::Gap { .. });
    local.earlier().ok().filter(|_| !skipped)
}

/// An instant as a reader in Paris expects it.
#[must_use]
pub fn paris_text(instant: Timestamp) -> String {
    PARIS
        .to_datetime(instant)
        .strftime("%d/%m/%Y à %H:%M")
        .to_string()
}

/// An instant in UTC to the second, as `2027-01-12T17:00:00Z`. A fraction of a
/// second is dropped, never rounded.
#[must_use]
pub fn utc_text(instant: Timestamp) -> String {
    format!("{instant:.0}")
}

/// The current day in Paris, which is the day of every vote.
#[must_use]
pub fn paris_day(now: Timestamp) -> Date {
    PARIS.to_datetime(now).date()
}

#[cfg(test)]
mod tests {
    use super::{
        Calendar, Hours, OpenRound, PARIS, Reminder, ReminderKind, Status, paris_day,
        paris_instant, paris_text, utc_text,
    };
    use crate::round::Round;
    use jiff::{
        SignedDuration, Timestamp,
        civil::{self, Date, Time},
        tz::Offset,
    };

    fn date(month: i8, day: i8) -> Date {
        civil::date(2027, month, day)
    }

    fn time(hour: i8) -> Time {
        civil::time(hour, 0, 0, 0)
    }

    fn calendar() -> Calendar {
        Calendar {
            first_round: date(4, 18),
            second_round: date(5, 2),
            hours: Hours {
                opens: time(8),
                first_closes: time(18),
                second_closes: time(20),
            },
        }
    }

    /// A Paris time that the clock change neither skips nor repeats.
    fn paris(month: i8, day: i8, hour: i8, minute: i8, second: i8) -> Timestamp {
        PARIS
            .to_ambiguous_timestamp(date(month, day).at(hour, minute, second, 0))
            .unambiguous()
            .unwrap()
    }

    fn utc(month: i8, day: i8, hour: i8, minute: i8) -> Timestamp {
        Offset::UTC
            .to_timestamp(date(month, day).at(hour, minute, 0, 0))
            .unwrap()
    }

    fn open_round_at(when: Timestamp) -> Option<OpenRound> {
        calendar().phase_at(when, false).open_round
    }

    const FIRST: OpenRound = OpenRound {
        round: Round::First,
        closes_at: civil::time(18, 0, 0, 0),
    };
    const SECOND: OpenRound = OpenRound {
        round: Round::Second,
        closes_at: civil::time(20, 0, 0, 0),
    };

    fn kinds_of(reminders: &[Reminder]) -> Vec<ReminderKind> {
        reminders.iter().map(|reminder| reminder.kind).collect()
    }

    #[test]
    fn a_normal_day_has_three_reminders_at_its_hours() {
        let reminders = calendar().reminders_from(date(1, 12));

        assert_eq!(
            reminders.get(..3).unwrap(),
            [
                Reminder {
                    at: paris(1, 12, 8, 0, 0),
                    kind: ReminderKind::VoteOpens,
                },
                Reminder {
                    at: paris(1, 12, 18, 0, 0),
                    kind: ReminderKind::FirstResults,
                },
                Reminder {
                    at: paris(1, 12, 20, 0, 0),
                    kind: ReminderKind::DayResults,
                },
            ]
        );
    }

    #[test]
    fn a_renewal_is_over_at_the_last_closing_of_its_last_day() {
        assert_eq!(
            calendar().renewal_finished_at(date(1, 19)),
            Some(paris(1, 19, 20, 0, 0))
        );
    }

    #[test]
    fn the_reminders_cover_exactly_one_week() {
        let reminders = calendar().reminders_from(date(1, 12));

        assert_eq!(reminders.len(), 21);
        assert_eq!(reminders.last().unwrap().at, paris(1, 18, 20, 0, 0));
    }

    #[test]
    fn a_day_of_silence_has_no_reminder() {
        let reminders = calendar().reminders_from(date(4, 12));
        let silent = date(4, 16)..=date(4, 18);

        assert!(
            reminders
                .iter()
                .all(|reminder| !silent.contains(&paris_day(reminder.at)))
        );
        assert_eq!(paris_day(reminders.last().unwrap().at), date(4, 15));
    }

    #[test]
    fn a_day_with_only_the_duel_has_two_reminders() {
        let reminders = calendar().reminders_from(date(4, 19));

        assert_eq!(
            kinds_of(reminders.get(..2).unwrap()),
            [ReminderKind::DuelOpens, ReminderKind::DayResults]
        );
        assert_eq!(paris_day(reminders.get(2).unwrap().at), date(4, 20));
    }

    #[test]
    fn nothing_rings_after_the_election() {
        assert_eq!(calendar().reminders_from(date(5, 3)), []);
    }

    #[test]
    fn reminders_follow_the_clock_change() {
        let reminders = calendar().reminders_from(date(3, 28));

        assert_eq!(reminders.first().unwrap().at, paris(3, 28, 8, 0, 0));
    }

    #[test]
    fn a_time_skipped_by_the_clock_change_is_left_out() {
        let mut calendar = calendar();
        calendar.hours.opens = time(2);

        let reminders = calendar.reminders_from(date(3, 28));

        assert_eq!(reminders.first().unwrap().kind, ReminderKind::FirstResults);
    }

    #[test]
    fn an_instant_reads_in_paris_time() {
        assert_eq!(paris_text(paris(1, 12, 21, 5, 0)), "12/01/2027 à 21:05");
        assert_eq!(paris_text(paris(7, 2, 21, 5, 0)), "02/07/2027 à 21:05");
    }

    #[test]
    fn an_instant_reads_in_utc_to_the_second() {
        let instant = paris(1, 12, 21, 5, 0) + SignedDuration::from_millis(999);

        assert_eq!(utc_text(instant), "2027-01-12T20:05:00Z");
        assert_eq!(utc_text(paris(7, 2, 21, 5, 0)), "2027-07-02T19:05:00Z");
    }

    #[test]
    fn a_paris_time_becomes_an_instant_in_both_seasons() {
        assert_eq!(
            paris_instant(date(1, 12), time(18)),
            Some(paris(1, 12, 18, 0, 0))
        );
        assert_eq!(
            paris_instant(date(7, 12), time(18)),
            Some(paris(7, 12, 18, 0, 0))
        );
    }

    #[test]
    fn a_time_skipped_by_the_clock_change_has_no_instant() {
        assert_eq!(paris_instant(date(3, 28), time(2)), None);
    }

    #[test]
    fn a_time_repeated_by_the_clock_change_is_its_first_occurrence() {
        // Paris goes back from UTC+2 to UTC+1 at 3:00 on October 31 2027.
        assert_eq!(
            paris_instant(date(10, 31), time(2)),
            Some(utc(10, 31, 0, 0))
        );
    }

    #[test]
    fn nothing_is_open_before_eight() {
        assert_eq!(open_round_at(paris(1, 12, 7, 59, 59)), None);
    }

    #[test]
    fn the_first_round_opens_at_eight_exactly() {
        assert_eq!(open_round_at(paris(1, 12, 8, 0, 0)), Some(FIRST));
    }

    #[test]
    fn the_first_round_runs_until_the_last_second() {
        assert_eq!(open_round_at(paris(1, 12, 17, 59, 59)), Some(FIRST));
    }

    #[test]
    fn the_second_round_starts_at_eighteen_exactly() {
        assert_eq!(open_round_at(paris(1, 12, 18, 0, 0)), Some(SECOND));
    }

    #[test]
    fn the_second_round_runs_until_the_last_second() {
        assert_eq!(open_round_at(paris(1, 12, 19, 59, 59)), Some(SECOND));
    }

    #[test]
    fn nothing_is_open_from_twenty() {
        assert_eq!(open_round_at(paris(1, 12, 20, 0, 0)), None);
    }

    #[test]
    fn opening_hours_follow_the_clock_change() {
        // Paris is UTC+1 on March 27 2027 and UTC+2 on March 28 2027.
        let before = utc(3, 27, 7, 0);
        let after = utc(3, 28, 6, 0);

        assert_eq!(open_round_at(before), Some(FIRST));
        assert_eq!(open_round_at(after), Some(FIRST));
    }

    #[test]
    fn the_day_changes_at_midnight_in_paris() {
        // 23:30 UTC on January 12 is already January 13 in Paris.
        let now = utc(1, 12, 23, 30);

        assert_eq!(paris_day(now), date(1, 13));
        assert_eq!(calendar().phase_at(now, false).day, date(1, 13));
    }

    #[test]
    fn a_normal_day_is_active_and_not_a_duel() {
        let phase = calendar().phase_at(paris(1, 12, 10, 0, 0), false);

        assert_eq!(phase.status, Status::Active);
        assert!(!phase.duel_only);
    }

    #[test]
    fn three_days_are_silent_around_each_round() {
        for (month, day) in [(4, 16), (4, 17), (4, 18), (4, 30), (5, 1), (5, 2)] {
            let phase = calendar().phase_at(paris(month, day, 10, 0, 0), false);

            assert_eq!(phase.status, Status::Silence, "{month}-{day}");
            assert_eq!(phase.open_round, None, "{month}-{day}");
        }
    }

    #[test]
    fn the_day_before_a_silence_is_active() {
        for (month, day) in [(4, 15), (4, 29)] {
            let phase = calendar().phase_at(paris(month, day, 10, 0, 0), false);

            assert_eq!(phase.status, Status::Active, "{month}-{day}");
        }
    }

    #[test]
    fn the_day_after_the_first_round_only_has_the_duel() {
        let phase = calendar().phase_at(paris(4, 19, 8, 0, 0), false);

        assert_eq!(phase.status, Status::Active);
        assert!(phase.duel_only);
        assert_eq!(phase.open_round, Some(SECOND));
    }

    #[test]
    fn the_duel_closes_at_twenty_between_the_rounds() {
        assert_eq!(open_round_at(paris(4, 29, 19, 59, 59)), Some(SECOND));
        assert_eq!(open_round_at(paris(4, 29, 20, 0, 0)), None);
    }

    #[test]
    fn neither_real_round_is_between_the_rounds() {
        assert!(!calendar().is_between_rounds(date(4, 18)));
        assert!(!calendar().is_between_rounds(date(5, 2)));
    }

    #[test]
    fn the_app_is_finished_after_the_second_round() {
        let phase = calendar().phase_at(paris(5, 3, 10, 0, 0), false);

        assert_eq!(phase.status, Status::Finished);
        assert_eq!(phase.open_round, None);
    }

    #[test]
    fn a_pause_closes_the_vote_on_a_normal_day() {
        let phase = calendar().phase_at(paris(1, 12, 10, 0, 0), true);

        assert_eq!(phase.status, Status::Paused);
        assert_eq!(phase.open_round, None);
    }

    #[test]
    fn silence_and_the_end_win_over_a_pause() {
        let silent = calendar().phase_at(paris(4, 17, 10, 0, 0), true);
        let finished = calendar().phase_at(paris(5, 3, 10, 0, 0), true);

        assert_eq!(silent.status, Status::Silence);
        assert_eq!(finished.status, Status::Finished);
    }

    #[test]
    fn nothing_is_due_before_the_first_close() {
        let due = calendar().rounds_due(date(1, 12), paris(1, 12, 17, 59, 59));

        assert_eq!(due, vec![]);
    }

    #[test]
    fn the_first_round_is_due_at_eighteen() {
        let due = calendar().rounds_due(date(1, 12), paris(1, 12, 18, 0, 0));

        assert_eq!(due, vec![Round::First]);
    }

    #[test]
    fn both_rounds_are_due_at_twenty() {
        let due = calendar().rounds_due(date(1, 12), paris(1, 12, 20, 0, 0));

        assert_eq!(due, vec![Round::First, Round::Second]);
    }

    #[test]
    fn a_past_day_is_fully_due_even_in_the_morning() {
        let due = calendar().rounds_due(date(1, 12), paris(1, 13, 1, 0, 0));

        assert_eq!(due, vec![Round::First, Round::Second]);
    }

    #[test]
    fn a_future_day_is_never_due() {
        let due = calendar().rounds_due(date(1, 13), paris(1, 12, 23, 0, 0));

        assert_eq!(due, vec![]);
    }

    #[test]
    fn silent_days_are_never_due() {
        let due = calendar().rounds_due(date(4, 17), paris(4, 19, 10, 0, 0));

        assert_eq!(due, vec![]);
    }

    #[test]
    fn days_after_the_election_are_never_due() {
        let due = calendar().rounds_due(date(5, 3), paris(5, 4, 10, 0, 0));

        assert_eq!(due, vec![]);
    }

    #[test]
    fn only_the_duel_is_due_between_the_rounds() {
        let due = calendar().rounds_due(date(4, 19), paris(4, 19, 20, 0, 0));

        assert_eq!(due, vec![Round::Second]);
    }
}
