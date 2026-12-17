//! Writes the public files. Only sheets, totals and counts of voters reach the
//! disk: nothing here ever reads who voted for whom.

pub mod documents;
pub mod site;

use crate::voting::duel_of;
use data::{
    candidates::{CandidateListing, all_candidates, all_contenders},
    closing::{ClosedRound, closed_rounds, round_blanks, round_results},
    settings::is_paused,
    shifts::{daily_flows, loyalty, round_transfers},
    votes::participation,
};
use documents::{
    Candidates, DayResult, DayVotes, History, Live, RoundResult, RoundVotes, Shifts, Today,
    photo_file,
};
use domain::{
    calendar::{Calendar, Phase},
    round::Round,
    shift::flow_shares,
    tally::{Blanks, Count},
};
use jiff::{SignedDuration, Timestamp, civil::Date};
use site::{CANDIDATES, HISTORY, LIVE, PublicSite, SHIFTS, TODAY};
use sqlx::PgPool;
use std::io;

const LIVE_SECONDS: i64 = 30;

#[derive(Debug, thiserror::Error)]
pub enum PublishError {
    #[error("database: {0}")]
    Database(#[from] sqlx::Error),
    #[error("disk: {0}")]
    Disk(#[from] io::Error),
    #[error("json: {0}")]
    Json(#[from] serde_json::Error),
    #[error("a candidate has no photo")]
    MissingPhoto,
}

/// Keeps the public files in step with the database.
#[derive(Debug)]
pub struct Publisher {
    site: PublicSite,
    today: Option<Vec<u8>>,
    live_at: Option<Timestamp>,
}

impl Publisher {
    #[must_use]
    pub const fn new(site: PublicSite) -> Self {
        Self {
            site,
            today: None,
            live_at: None,
        }
    }

    /// Publishes whatever changed. `today.json` announces every change, so the
    /// results are written first: a phone that reads a closure there always
    /// finds its results. A failed pass is retried on the next call.
    ///
    /// # Errors
    ///
    /// Fails if the database or the disk refuses.
    pub async fn publish_due(
        &mut self,
        pool: &PgPool,
        calendar: &Calendar,
        now: Timestamp,
    ) -> Result<(), PublishError> {
        let phase = calendar.phase_at(now, is_paused(pool).await?);
        let today = serde_json::to_vec(&today_document(pool, calendar, &phase).await?)?;
        let has_news = self.today.as_ref() != Some(&today);
        if has_news {
            self.publish_results(pool).await?;
            self.site.write(TODAY, &today).await?;
            self.today = Some(today);
        }
        if has_news || self.live_is_due(now) {
            let voters = match phase.open_round {
                Some(open) => {
                    let duel = duel_of(pool, calendar, phase.day, open.round).await?;
                    participation(pool, phase.day, open.round, duel.as_ref()).await?
                }
                None => 0,
            };
            let live = serde_json::to_vec(&Live::new(&phase, voters))?;
            self.site.write(LIVE, &live).await?;
            self.live_at = Some(now);
        }
        Ok(())
    }

    fn live_is_due(&self, now: Timestamp) -> bool {
        self.live_at
            .is_none_or(|at| now.duration_since(at) >= SignedDuration::from_secs(LIVE_SECONDS))
    }

    /// Rewrites the results from the database. Only closed rounds get here, so
    /// no score can leave before its close. A round without a vote, blank or
    /// not, stays out, or the eve of the launch would show as an empty day.
    async fn publish_results(&self, pool: &PgPool) -> Result<(), PublishError> {
        let contenders = all_contenders(pool).await?;
        let closed = closed_rounds(pool).await?;
        let mut days: Vec<Date> = closed.iter().map(|closed| closed.day).collect();
        days.dedup();

        let mut history = Vec::with_capacity(days.len());
        let mut shifts_day = None;
        for day in days {
            let mut votes = Vec::new();
            let mut results = Vec::new();
            for closed in closed.iter().filter(|closed| closed.day == day) {
                let Some((counts, blanks)) = round_votes(pool, closed).await? else {
                    continue;
                };
                if closed.round == Round::First {
                    shifts_day = Some(day);
                }
                votes.push(RoundVotes::new(closed.round, &counts, blanks));
                results.push(RoundResult::new(closed.round, &contenders, &counts, blanks));
            }
            if results.is_empty() {
                continue;
            }
            let file = serde_json::to_vec(&DayVotes::new(day, votes))?;
            self.site.write_day(day, &file).await?;
            history.push(DayResult::new(day, results));
        }
        let history = History { days: history };
        self.site
            .write(HISTORY, &serde_json::to_vec(&history)?)
            .await?;

        let shifts = serde_json::to_vec(&shifts_document(pool, shifts_day).await?)?;
        self.site.write(SHIFTS, &shifts).await?;
        Ok(())
    }
}

async fn today_document(
    pool: &PgPool,
    calendar: &Calendar,
    phase: &Phase,
) -> Result<Today, sqlx::Error> {
    let duel = duel_of(pool, calendar, phase.day, Round::Second).await?;
    let closed = closed_rounds(pool).await?;
    let mut last_published = None;
    for round in closed.iter().rev() {
        if round_votes(pool, round).await?.is_some() {
            last_published = Some(round);
            break;
        }
    }
    Ok(Today::new(phase, calendar, duel.as_ref(), last_published))
}

/// The votes of a closed round, or nothing if it had none, blank or not. Such a
/// round never reaches the results, so it is never named as the last closure
/// either: the app would wait for its results all evening.
async fn round_votes(
    pool: &PgPool,
    closed: &ClosedRound,
) -> Result<Option<(Vec<Count>, Blanks)>, sqlx::Error> {
    let counts = round_results(pool, closed.day, closed.round).await?;
    let blanks = round_blanks(pool, closed.day, closed.round).await?;
    Ok((!counts.is_empty() || blanks.total() > 0).then_some((counts, blanks)))
}

/// The shifts compare first rounds, so they stay on the latest one while only
/// the duel remains.
async fn shifts_document(pool: &PgPool, day: Option<Date>) -> Result<Shifts, sqlx::Error> {
    let Some(day) = day else {
        return Ok(Shifts::default());
    };
    Ok(Shifts::new(
        day,
        &flow_shares(&daily_flows(pool, day).await?),
        &flow_shares(&round_transfers(pool, day).await?),
        &loyalty(pool, day).await?,
    ))
}

/// True if the public list says exactly what the database says.
///
/// # Errors
///
/// Fails if a document cannot be built.
pub async fn candidates_are_published(
    listing: &[CandidateListing],
    site: &PublicSite,
) -> Result<bool, PublishError> {
    let Some(candidates) = Candidates::new(listing) else {
        return Ok(false);
    };
    let document = serde_json::to_vec(&candidates)?;
    Ok(site.read(CANDIDATES).await.as_deref() == Some(&document))
}

/// Publishes the candidates, their photos and their logos, which share one
/// folder. The images go first, since the list names them, and the replaced ones
/// leave last.
///
/// # Errors
///
/// Fails if the database or the disk refuses, or if a candidate has no photo.
pub async fn publish_candidates(pool: &PgPool, site: &PublicSite) -> Result<(), PublishError> {
    let listing = all_candidates(pool).await?;
    let candidates = Candidates::new(&listing).ok_or(PublishError::MissingPhoto)?;
    let images: Vec<_> = listing
        .iter()
        .flat_map(|candidate| [candidate.photo.as_ref(), candidate.logo.as_ref()])
        .flatten()
        .filter_map(|image| photo_file(image).map(|file| (file, image)))
        .collect();
    let mut files = Vec::with_capacity(images.len());
    for (file, image) in images {
        site.write_photo(&file, image).await?;
        files.push(file);
    }
    let document = serde_json::to_vec(&candidates)?;
    site.write(CANDIDATES, &document).await?;
    site.keep_only_photos(&files).await?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::{PublishError, Publisher, candidates_are_published, publish_candidates};
    use crate::{
        closing::close_due_rounds,
        publishing::site::{CANDIDATES, HISTORY, LIVE, PublicSite, SHIFTS, TODAY},
        testing::{add_candidate, add_voter, calendar, choice, date, id, paris},
    };
    use data::{
        candidates::{all_candidates, deactivate_candidate, store_logo, store_photo},
        duels::set_finalists,
        renewals::set_renewal,
        settings::set_paused,
        votes::{NewVote, record_vote},
    };
    use domain::{ballot::Choice, calendar::paris_day, ids::VoterKey, round::Round, tally::Duel};
    use jiff::{SignedDuration, Timestamp};
    use serde_json::{Value, json};
    use sqlx::PgPool;
    use std::fs;
    use tempfile::{TempDir, tempdir};

    const JPEG: &[u8] = &[0xFF, 0xD8, 0xFF, 0xE0];
    const OTHER_JPEG: &[u8] = &[0xFF, 0xD8, 0xFF, 0xE1];
    const PNG: &[u8] = b"\x89PNG\r\n\x1a\n";
    const DAY_FILE: &str = "days/2027-01-12.json";

    struct Stage {
        folder: TempDir,
        site: PublicSite,
        publisher: Publisher,
    }

    fn stage() -> Stage {
        let folder = tempdir().unwrap();
        let site = PublicSite::new(folder.path());
        Stage {
            publisher: Publisher::new(site.clone()),
            site,
            folder,
        }
    }

    impl Stage {
        async fn publish(&mut self, pool: &PgPool, now: Timestamp) {
            self.publisher
                .publish_due(pool, &calendar(), now)
                .await
                .unwrap();
        }

        async fn close_and_publish(&mut self, pool: &PgPool, now: Timestamp) {
            close_due_rounds(pool, &calendar(), now).await.unwrap();
            self.publish(pool, now).await;
        }

        async fn json(&self, name: &str) -> Value {
            serde_json::from_slice(&self.site.read(name).await.unwrap()).unwrap()
        }

        /// Everything a phone could download.
        fn every_public_file(&self) -> String {
            let mut folders = vec![self.folder.path().to_path_buf()];
            let mut text = String::new();
            while let Some(folder) = folders.pop() {
                for entry in fs::read_dir(folder).unwrap() {
                    let path = entry.unwrap().path();
                    if path.is_dir() {
                        folders.push(path);
                    } else {
                        text.push_str(&fs::read_to_string(path).unwrap());
                    }
                }
            }
            text
        }
    }

    async fn vote(
        pool: &PgPool,
        voter: char,
        at: Timestamp,
        round: Round,
        candidate: &str,
    ) -> VoterKey {
        cast(pool, voter, at, round, &choice(candidate)).await
    }

    async fn vote_blank(pool: &PgPool, voter: char, at: Timestamp, round: Round) -> VoterKey {
        cast(pool, voter, at, round, &Choice::Blank).await
    }

    async fn cast(
        pool: &PgPool,
        voter: char,
        at: Timestamp,
        round: Round,
        choice: &Choice,
    ) -> VoterKey {
        let key = add_voter(pool, voter).await;
        record_vote(
            pool,
            &NewVote {
                voter: &key,
                day: paris_day(at),
                round,
                choice,
                at,
            },
        )
        .await
        .unwrap();
        key
    }

    async fn two_candidates(pool: &PgPool) {
        add_candidate(pool, "alpha").await;
        add_candidate(pool, "bravo").await;
    }

    /// A first round won by `alpha`, two votes to one.
    async fn first_round(pool: &PgPool) {
        two_candidates(pool).await;
        let at = paris(1, 12, 10);
        vote(pool, 'a', at, Round::First, "alpha").await;
        vote(pool, 'b', at, Round::First, "alpha").await;
        vote(pool, 'c', at, Round::First, "bravo").await;
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn no_score_leaves_before_the_close(pool: PgPool) {
        first_round(&pool).await;
        let mut stage = stage();

        stage.close_and_publish(&pool, paris(1, 12, 11)).await;

        let public = stage.every_public_file();
        assert!(!public.contains("alpha"));
        assert!(!public.contains("bravo"));
        assert_eq!(stage.json(HISTORY).await, json!({"days": []}));
        assert_eq!(stage.json(SHIFTS).await["day"], Value::Null);
        assert_eq!(stage.json(LIVE).await["voters"], json!(3));
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn the_first_close_publishes_the_round_and_the_duel(pool: PgPool) {
        first_round(&pool).await;
        let mut stage = stage();

        stage.close_and_publish(&pool, paris(1, 12, 18)).await;

        let today = stage.json(TODAY).await;
        assert_eq!(today["open_round"]["round"], json!(2));
        assert_eq!(today["duel"], json!({"first": "alpha", "second": "bravo"}));
        assert_eq!(
            today["last_closure"],
            json!({"day": "2027-01-12", "round": 1})
        );
        let history = stage.json(HISTORY).await;
        assert_eq!(history["days"][0]["day"], json!("2027-01-12"));
        assert_eq!(history["days"][0]["winner"], Value::Null);
        assert_eq!(history["days"][0]["rounds"][0]["direct_votes"], json!(3));
        assert_eq!(
            history["days"][0]["rounds"][0]["ranking"][0]["candidate"],
            json!("alpha")
        );
        assert_eq!(history["days"][0]["rounds"].as_array().unwrap().len(), 1);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn the_second_close_names_the_winner_of_the_day(pool: PgPool) {
        first_round(&pool).await;
        let mut stage = stage();
        stage.close_and_publish(&pool, paris(1, 12, 18)).await;
        let at = paris(1, 12, 19);
        vote(&pool, 'a', at, Round::Second, "bravo").await;

        stage.close_and_publish(&pool, paris(1, 12, 20)).await;

        let history = stage.json(HISTORY).await;
        assert_eq!(history["days"][0]["winner"], json!("bravo"));
        assert_eq!(history["days"][0]["rounds"].as_array().unwrap().len(), 2);
        assert_eq!(stage.json(TODAY).await["open_round"], Value::Null);
        assert_eq!(stage.json(TODAY).await["last_closure"]["round"], json!(2));
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_day_keeps_its_own_rounds_when_the_next_one_closes(pool: PgPool) {
        first_round(&pool).await;
        let mut stage = stage();
        stage.close_and_publish(&pool, paris(1, 12, 18)).await;
        vote(&pool, 'a', paris(1, 12, 19), Round::Second, "alpha").await;
        stage.close_and_publish(&pool, paris(1, 12, 20)).await;
        vote(&pool, 'a', paris(1, 13, 10), Round::First, "bravo").await;

        stage.close_and_publish(&pool, paris(1, 13, 18)).await;

        let rounds = stage.json(DAY_FILE).await["rounds"].clone();
        assert_eq!(rounds.as_array().unwrap().len(), 2);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_day_file_is_rewritten_when_its_second_round_closes(pool: PgPool) {
        first_round(&pool).await;
        let mut stage = stage();
        stage.close_and_publish(&pool, paris(1, 12, 18)).await;
        vote(&pool, 'a', paris(1, 12, 19), Round::Second, "alpha").await;

        stage.close_and_publish(&pool, paris(1, 12, 20)).await;

        assert_eq!(
            stage.json(DAY_FILE).await,
            json!({
                "day": "2027-01-12",
                "rounds": [
                    {"round": 1, "votes": {"alpha": 2, "bravo": 1}, "blank": 0},
                    {"round": 2, "votes": {"alpha": 1}, "blank": 0},
                ],
            })
        );
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_round_without_a_vote_stays_out_of_the_results(pool: PgPool) {
        first_round(&pool).await;
        let mut stage = stage();

        stage.close_and_publish(&pool, paris(1, 12, 20)).await;

        assert_eq!(stage.site.read("days/2027-01-11.json").await, None);
        let history = stage.json(HISTORY).await;
        assert_eq!(history["days"].as_array().unwrap().len(), 1);
        assert_eq!(history["days"][0]["rounds"].as_array().unwrap().len(), 1);
        assert_eq!(history["days"][0]["winner"], Value::Null);
        assert_eq!(
            stage.json(TODAY).await["last_closure"],
            json!({"day": "2027-01-12", "round": 1})
        );
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn no_closure_is_named_before_the_first_vote(pool: PgPool) {
        two_candidates(&pool).await;
        let mut stage = stage();

        stage.close_and_publish(&pool, paris(1, 12, 20)).await;

        assert_eq!(stage.json(TODAY).await["last_closure"], Value::Null);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn the_shifts_ignore_a_first_round_without_a_vote(pool: PgPool) {
        first_round(&pool).await;
        let mut stage = stage();
        stage.close_and_publish(&pool, paris(1, 12, 20)).await;

        stage.close_and_publish(&pool, paris(1, 13, 20)).await;

        assert_eq!(stage.json(SHIFTS).await["day"], json!("2027-01-12"));
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn each_closed_day_has_its_own_file(pool: PgPool) {
        first_round(&pool).await;
        let mut stage = stage();
        stage.close_and_publish(&pool, paris(1, 12, 20)).await;
        let at = paris(1, 13, 10);
        vote(&pool, 'a', at, Round::First, "bravo").await;

        stage.close_and_publish(&pool, paris(1, 13, 20)).await;

        assert_eq!(stage.json(DAY_FILE).await["day"], json!("2027-01-12"));
        assert_eq!(
            stage.json("days/2027-01-13.json").await["rounds"][0]["votes"],
            json!({"bravo": 1})
        );
        assert_eq!(
            stage.json(HISTORY).await["days"].as_array().unwrap().len(),
            2
        );
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn the_file_of_a_day_gives_only_the_closed_rounds(pool: PgPool) {
        first_round(&pool).await;
        let mut stage = stage();
        let during_the_duel = paris(1, 12, 19);
        close_due_rounds(&pool, &calendar(), paris(1, 12, 18))
            .await
            .unwrap();
        vote(&pool, 'd', during_the_duel, Round::Second, "bravo").await;

        stage.publish(&pool, during_the_duel).await;

        assert_eq!(
            stage.json(DAY_FILE).await["rounds"],
            json!([{"round": 1, "votes": {"alpha": 2, "bravo": 1}, "blank": 0}])
        );
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_renewed_vote_counts_in_the_file_of_the_day(pool: PgPool) {
        first_round(&pool).await;
        let renewed = add_voter(&pool, 'd').await;
        set_renewal(&pool, &renewed, &choice("bravo"), date(1, 12))
            .await
            .unwrap();
        let mut stage = stage();

        stage.close_and_publish(&pool, paris(1, 12, 18)).await;

        assert_eq!(
            stage.json(DAY_FILE).await["rounds"][0]["votes"],
            json!({"alpha": 2, "bravo": 2})
        );
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn the_blanks_are_published_apart_from_the_ranking(pool: PgPool) {
        first_round(&pool).await;
        vote_blank(&pool, 'd', paris(1, 12, 10), Round::First).await;
        let renewed = add_voter(&pool, 'e').await;
        set_renewal(&pool, &renewed, &Choice::Blank, date(1, 12))
            .await
            .unwrap();
        let mut stage = stage();

        stage.close_and_publish(&pool, paris(1, 12, 18)).await;

        assert_eq!(
            stage.json(DAY_FILE).await["rounds"],
            json!([{"round": 1, "votes": {"alpha": 2, "bravo": 1}, "blank": 2}])
        );
        // The renewal also voted the evening before, alone and blank.
        let history = stage.json(HISTORY).await;
        assert_eq!(history["days"][0]["day"], json!("2027-01-11"));
        assert_eq!(history["days"][0]["rounds"][0]["blank_votes"], json!(1));
        assert_eq!(
            history["days"][1]["rounds"][0],
            json!({
                "round": 1,
                "direct_votes": 4,
                "renewed_votes": 1,
                "blank_votes": 2,
                "ranking": [
                    {"candidate": "alpha", "votes": 2, "share_tenths": 667},
                    {"candidate": "bravo", "votes": 1, "share_tenths": 333},
                ],
            })
        );
        assert_eq!(
            stage.json(TODAY).await["duel"],
            json!({"first": "alpha", "second": "bravo"})
        );
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_blank_majority_in_the_duel_leaves_the_day_to_the_first_candidate(pool: PgPool) {
        first_round(&pool).await;
        let mut stage = stage();
        stage.close_and_publish(&pool, paris(1, 12, 18)).await;
        let at = paris(1, 12, 19);
        vote(&pool, 'a', at, Round::Second, "bravo").await;
        vote_blank(&pool, 'b', at, Round::Second).await;
        vote_blank(&pool, 'c', at, Round::Second).await;

        stage.close_and_publish(&pool, paris(1, 12, 20)).await;

        let day = stage.json(HISTORY).await["days"][0].clone();
        assert_eq!(day["winner"], json!("bravo"));
        assert_eq!(day["rounds"][1]["blank_votes"], json!(2));
        assert_eq!(day["rounds"][1]["direct_votes"], json!(3));
        assert_eq!(
            day["rounds"][1]["ranking"],
            json!([{"candidate": "bravo", "votes": 1, "share_tenths": 1000}])
        );
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_round_of_blank_votes_only_is_published_without_a_winner(pool: PgPool) {
        first_round(&pool).await;
        let mut stage = stage();
        stage.close_and_publish(&pool, paris(1, 12, 18)).await;
        vote_blank(&pool, 'a', paris(1, 12, 19), Round::Second).await;

        stage.close_and_publish(&pool, paris(1, 12, 20)).await;

        let day = stage.json(HISTORY).await["days"][0].clone();
        assert_eq!(day["rounds"].as_array().unwrap().len(), 2);
        assert_eq!(day["rounds"][1]["blank_votes"], json!(1));
        assert_eq!(day["rounds"][1]["ranking"], json!([]));
        assert_eq!(day["winner"], Value::Null);
        assert_eq!(
            stage.json(DAY_FILE).await["rounds"][1],
            json!({"round": 2, "votes": {}, "blank": 1})
        );
        assert_eq!(stage.json(TODAY).await["last_closure"]["round"], json!(2));
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn the_participation_counts_the_blank_votes(pool: PgPool) {
        two_candidates(&pool).await;
        let at = paris(1, 12, 10);
        vote(&pool, 'a', at, Round::First, "alpha").await;
        vote_blank(&pool, 'b', at, Round::First).await;
        let mut stage = stage();

        stage.publish(&pool, at).await;

        assert_eq!(stage.json(LIVE).await["voters"], json!(2));
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_withdrawn_candidate_stays_in_the_results_of_their_days(pool: PgPool) {
        first_round(&pool).await;
        let mut stage = stage();
        close_due_rounds(&pool, &calendar(), paris(1, 12, 18))
            .await
            .unwrap();
        deactivate_candidate(&pool, &id("bravo")).await.unwrap();

        stage.publish(&pool, paris(1, 12, 18)).await;

        let ranking = stage.json(HISTORY).await["days"][0]["rounds"][0]["ranking"].clone();
        assert_eq!(ranking.as_array().unwrap().len(), 2);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn the_shifts_cover_the_latest_first_round(pool: PgPool) {
        first_round(&pool).await;
        let mut stage = stage();
        stage.close_and_publish(&pool, paris(1, 12, 20)).await;
        let next_day = paris(1, 13, 10);
        vote(&pool, 'a', next_day, Round::First, "bravo").await;
        vote(&pool, 'b', next_day, Round::First, "alpha").await;
        vote(&pool, 'd', next_day, Round::First, "alpha").await;
        close_due_rounds(&pool, &calendar(), paris(1, 13, 18))
            .await
            .unwrap();
        vote(&pool, 'a', paris(1, 13, 19), Round::Second, "alpha").await;
        vote(&pool, 'b', paris(1, 13, 19), Round::Second, "alpha").await;

        stage.close_and_publish(&pool, paris(1, 13, 20)).await;

        let shifts = stage.json(SHIFTS).await;
        assert_eq!(shifts["day"], json!("2027-01-13"));
        assert_eq!(
            shifts["daily"],
            json!([
                {"from": "alpha", "to": "alpha", "voters": 1, "share_tenths": 500},
                {"from": "alpha", "to": "bravo", "voters": 1, "share_tenths": 500},
            ])
        );
        assert_eq!(
            shifts["transfers"],
            json!([
                {"from": "alpha", "to": "alpha", "voters": 1, "share_tenths": 1000},
                {"from": "bravo", "to": "alpha", "voters": 1, "share_tenths": 1000},
            ])
        );
        assert_eq!(
            shifts["loyalty"],
            json!([
                {"candidate": "alpha", "loyal": 2, "voters": 2, "share_tenths": 1000},
                {"candidate": "bravo", "loyal": 1, "voters": 2, "share_tenths": 500},
            ])
        );
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn the_shifts_stay_on_the_last_first_round_during_the_duel(pool: PgPool) {
        two_candidates(&pool).await;
        let thursday = paris(4, 15, 10);
        vote(&pool, 'a', thursday, Round::First, "alpha").await;
        set_finalists(
            &pool,
            &Duel {
                first: id("alpha"),
                second: id("bravo"),
            },
        )
        .await
        .unwrap();
        close_due_rounds(&pool, &calendar(), paris(4, 15, 20))
            .await
            .unwrap();
        vote(&pool, 'a', paris(4, 20, 10), Round::Second, "alpha").await;
        let mut stage = stage();

        stage.close_and_publish(&pool, paris(4, 20, 20)).await;

        assert_eq!(stage.json(SHIFTS).await["day"], json!("2027-04-15"));
        assert_eq!(
            stage.json(TODAY).await["last_closure"],
            json!({"day": "2027-04-20", "round": 2})
        );
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn only_the_finalists_remain_between_the_real_rounds(pool: PgPool) {
        two_candidates(&pool).await;
        set_finalists(
            &pool,
            &Duel {
                first: id("alpha"),
                second: id("bravo"),
            },
        )
        .await
        .unwrap();
        let mut stage = stage();

        stage.publish(&pool, paris(4, 20, 10)).await;

        let today = stage.json(TODAY).await;
        assert_eq!(today["duel_only"], json!(true));
        assert_eq!(today["open_round"]["round"], json!(2));
        assert_eq!(today["duel"], json!({"first": "alpha", "second": "bravo"}));
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn silence_keeps_every_result_and_only_stops_the_vote(pool: PgPool) {
        first_round(&pool).await;
        let mut stage = stage();
        stage.close_and_publish(&pool, paris(1, 12, 20)).await;

        stage.publish(&pool, paris(4, 16, 0)).await;

        assert!(stage.site.read(HISTORY).await.is_some());
        assert!(stage.site.read(SHIFTS).await.is_some());
        assert!(stage.site.read(DAY_FILE).await.is_some());
        let today = stage.json(TODAY).await;
        assert_eq!(today["status"], json!("silence"));
        assert_eq!(today["open_round"], Value::Null);
        assert_eq!(today["last_closure"]["day"], json!("2027-01-12"));
        assert_eq!(stage.json(LIVE).await["voters"], json!(0));
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_pause_is_public_at_once_and_the_results_stay(pool: PgPool) {
        first_round(&pool).await;
        let mut stage = stage();
        stage.close_and_publish(&pool, paris(1, 12, 20)).await;

        set_paused(&pool, true).await.unwrap();
        stage.publish(&pool, paris(1, 12, 20)).await;

        assert_eq!(stage.json(TODAY).await["status"], json!("pause"));
        assert!(stage.site.read(DAY_FILE).await.is_some());
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_pass_without_news_writes_nothing(pool: PgPool) {
        two_candidates(&pool).await;
        let mut stage = stage();
        let now = paris(1, 12, 10);
        stage.publish(&pool, now).await;
        fs::remove_file(stage.folder.path().join("v1").join(HISTORY)).unwrap();

        stage
            .publish(&pool, now + SignedDuration::from_secs(1))
            .await;

        assert_eq!(stage.site.read(HISTORY).await, None);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_close_after_the_change_of_phase_still_reaches_the_public(pool: PgPool) {
        first_round(&pool).await;
        let mut stage = stage();
        let closing_time = paris(1, 12, 18);
        stage.publish(&pool, closing_time).await;
        assert_eq!(stage.json(HISTORY).await, json!({"days": []}));

        stage.close_and_publish(&pool, closing_time).await;

        assert_eq!(
            stage.json(HISTORY).await["days"].as_array().unwrap().len(),
            1
        );
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn the_announcement_waits_for_its_results(pool: PgPool) {
        first_round(&pool).await;
        let mut stage = stage();
        let in_the_way = stage.folder.path().join("v1/history.json/inside");
        fs::create_dir_all(&in_the_way).unwrap();
        let now = paris(1, 12, 18);
        close_due_rounds(&pool, &calendar(), now).await.unwrap();

        let refused = stage.publisher.publish_due(&pool, &calendar(), now).await;

        assert!(refused.is_err());
        assert_eq!(stage.site.read(TODAY).await, None);

        fs::remove_dir_all(in_the_way.parent().unwrap()).unwrap();
        stage.publish(&pool, now).await;

        assert_eq!(stage.json(TODAY).await["last_closure"]["round"], json!(1));
        assert_eq!(
            stage.json(HISTORY).await["days"].as_array().unwrap().len(),
            1
        );
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn the_participation_counts_the_renewals_from_the_opening_of_each_round(pool: PgPool) {
        first_round(&pool).await;
        add_candidate(&pool, "charlie").await;
        for (digit, renewed) in [('d', "bravo"), ('e', "charlie")] {
            let voter = add_voter(&pool, digit).await;
            set_renewal(&pool, &voter, &choice(renewed), date(1, 12))
                .await
                .unwrap();
        }
        let mut stage = stage();

        stage.close_and_publish(&pool, paris(1, 12, 11)).await;
        assert_eq!(stage.json(LIVE).await["voters"], json!(5));

        // Only alpha and bravo are in the duel.
        stage.close_and_publish(&pool, paris(1, 12, 18)).await;
        let live = stage.json(LIVE).await;
        assert_eq!(live["round"], json!(2));
        assert_eq!(live["voters"], json!(1));
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn the_participation_refreshes_every_thirty_seconds(pool: PgPool) {
        two_candidates(&pool).await;
        let mut stage = stage();
        let start = paris(1, 12, 10);
        stage.publish(&pool, start).await;
        vote(&pool, 'a', start, Round::First, "alpha").await;

        stage
            .publish(&pool, start + SignedDuration::from_secs(29))
            .await;
        assert_eq!(stage.json(LIVE).await["voters"], json!(0));

        stage
            .publish(&pool, start + SignedDuration::from_secs(30))
            .await;
        assert_eq!(stage.json(LIVE).await["voters"], json!(1));

        vote(&pool, 'b', start, Round::First, "alpha").await;
        stage
            .publish(&pool, start + SignedDuration::from_secs(59))
            .await;
        assert_eq!(stage.json(LIVE).await["voters"], json!(1));
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn the_participation_follows_the_change_of_round_at_once(pool: PgPool) {
        first_round(&pool).await;
        let mut stage = stage();
        stage.publish(&pool, paris(1, 12, 10)).await;

        stage.publish(&pool, paris(1, 12, 18)).await;

        let live = stage.json(LIVE).await;
        assert_eq!(live["round"], json!(2));
        assert_eq!(live["voters"], json!(0));
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_restart_publishes_everything_again(pool: PgPool) {
        first_round(&pool).await;
        let mut stage = stage();
        let now = paris(1, 12, 20);
        stage.close_and_publish(&pool, now).await;
        fs::remove_file(stage.folder.path().join("v1").join(HISTORY)).unwrap();

        let mut restarted = Publisher::new(stage.site.clone());
        restarted
            .publish_due(&pool, &calendar(), now)
            .await
            .unwrap();

        assert!(stage.site.read(HISTORY).await.is_some());
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_database_failure_is_reported(pool: PgPool) {
        let mut stage = stage();
        pool.close().await;

        let refused = stage
            .publisher
            .publish_due(&pool, &calendar(), paris(1, 12, 10))
            .await;

        assert!(refused.is_err());
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn publishing_writes_the_list_and_its_photos(pool: PgPool) {
        add_candidate(&pool, "alpha").await;
        add_candidate(&pool, "bravo").await;
        store_photo(&pool, &id("alpha"), JPEG).await.unwrap();
        store_photo(&pool, &id("bravo"), OTHER_JPEG).await.unwrap();
        let stage = stage();

        publish_candidates(&pool, &stage.site).await.unwrap();

        let list = stage.json(CANDIDATES).await;
        let first = list["candidates"][0]["photo"].as_str().unwrap();
        let second = list["candidates"][1]["photo"].as_str().unwrap();
        assert_eq!(stage.site.read(first).await.unwrap(), JPEG);
        assert_eq!(stage.site.read(second).await.unwrap(), OTHER_JPEG);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn publishing_removes_a_replaced_photo(pool: PgPool) {
        add_candidate(&pool, "alpha").await;
        store_photo(&pool, &id("alpha"), JPEG).await.unwrap();
        let stage = stage();
        publish_candidates(&pool, &stage.site).await.unwrap();
        let list = stage.json(CANDIDATES).await;
        let old = list["candidates"][0]["photo"].as_str().unwrap();

        store_photo(&pool, &id("alpha"), OTHER_JPEG).await.unwrap();
        publish_candidates(&pool, &stage.site).await.unwrap();

        let list = stage.json(CANDIDATES).await;
        let new = list["candidates"][0]["photo"].as_str().unwrap();
        assert_ne!(old, new);
        assert_eq!(stage.site.read(old).await, None);
        assert_eq!(stage.site.read(new).await.unwrap(), OTHER_JPEG);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn publishing_writes_the_logos_next_to_the_photos(pool: PgPool) {
        add_candidate(&pool, "alpha").await;
        add_candidate(&pool, "bravo").await;
        store_photo(&pool, &id("alpha"), JPEG).await.unwrap();
        store_photo(&pool, &id("bravo"), JPEG).await.unwrap();
        store_logo(&pool, &id("alpha"), OTHER_JPEG).await.unwrap();
        let stage = stage();

        publish_candidates(&pool, &stage.site).await.unwrap();

        let list = stage.json(CANDIDATES).await;
        let photo = list["candidates"][0]["photo"].as_str().unwrap();
        let logo = list["candidates"][0]["party_logo"].as_str().unwrap();
        assert_eq!(stage.site.read(photo).await.unwrap(), JPEG);
        assert_eq!(stage.site.read(logo).await.unwrap(), OTHER_JPEG);
        assert_eq!(list["candidates"][1]["party_logo"], Value::Null);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn publishing_removes_a_replaced_logo(pool: PgPool) {
        add_candidate(&pool, "alpha").await;
        store_photo(&pool, &id("alpha"), PNG).await.unwrap();
        store_logo(&pool, &id("alpha"), JPEG).await.unwrap();
        let stage = stage();
        publish_candidates(&pool, &stage.site).await.unwrap();
        let list = stage.json(CANDIDATES).await;
        let old = list["candidates"][0]["party_logo"].as_str().unwrap();

        store_logo(&pool, &id("alpha"), OTHER_JPEG).await.unwrap();
        publish_candidates(&pool, &stage.site).await.unwrap();

        let list = stage.json(CANDIDATES).await;
        let new = list["candidates"][0]["party_logo"].as_str().unwrap();
        assert_eq!(stage.site.read(old).await, None);
        assert_eq!(stage.site.read(new).await.unwrap(), OTHER_JPEG);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_new_logo_counts_as_a_change_to_publish(pool: PgPool) {
        add_candidate(&pool, "alpha").await;
        store_photo(&pool, &id("alpha"), PNG).await.unwrap();
        let stage = stage();
        publish_candidates(&pool, &stage.site).await.unwrap();

        store_logo(&pool, &id("alpha"), JPEG).await.unwrap();

        let listing = all_candidates(&pool).await.unwrap();
        assert!(
            !candidates_are_published(&listing, &stage.site)
                .await
                .unwrap()
        );
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_candidate_without_a_photo_stops_the_publication(pool: PgPool) {
        add_candidate(&pool, "alpha").await;
        add_candidate(&pool, "bravo").await;
        store_photo(&pool, &id("alpha"), JPEG).await.unwrap();
        let stage = stage();

        let refused = publish_candidates(&pool, &stage.site).await;

        assert!(matches!(refused, Err(PublishError::MissingPhoto)));
        assert_eq!(stage.site.read(CANDIDATES).await, None);
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_stored_file_that_is_no_photo_stops_the_publication(pool: PgPool) {
        add_candidate(&pool, "alpha").await;
        store_photo(&pool, &id("alpha"), b"text").await.unwrap();
        let stage = stage();

        let refused = publish_candidates(&pool, &stage.site).await;

        assert!(matches!(refused, Err(PublishError::MissingPhoto)));
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn a_list_missing_a_photo_never_counts_as_published(pool: PgPool) {
        add_candidate(&pool, "alpha").await;
        let stage = stage();

        let listing = all_candidates(&pool).await.unwrap();

        assert!(
            !candidates_are_published(&listing, &stage.site)
                .await
                .unwrap()
        );
    }

    #[sqlx::test(migrator = "data::MIGRATOR")]
    async fn the_list_is_published_only_when_it_says_the_same_thing(pool: PgPool) {
        add_candidate(&pool, "alpha").await;
        store_photo(&pool, &id("alpha"), JPEG).await.unwrap();
        let stage = stage();
        let is_published = async |pool: &PgPool| {
            candidates_are_published(&all_candidates(pool).await.unwrap(), &stage.site)
                .await
                .unwrap()
        };
        assert!(!is_published(&pool).await);

        publish_candidates(&pool, &stage.site).await.unwrap();
        assert!(is_published(&pool).await);

        add_candidate(&pool, "bravo").await;
        store_photo(&pool, &id("bravo"), JPEG).await.unwrap();
        assert!(!is_published(&pool).await);
    }
}
