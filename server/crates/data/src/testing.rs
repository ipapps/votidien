//! Shared test fixtures.

use crate::{
    candidates::{CandidateRecord, upsert_candidate},
    votes::{NewVote, ensure_voter, record_vote},
};
use domain::{
    ballot::Choice,
    ids::{CandidateId, VoterKey},
    round::Round,
};
use jiff::{
    Timestamp,
    civil::{self, Date},
    tz::Offset,
};
use sqlx::PgPool;

pub fn day(number: i8) -> Date {
    civil::date(2027, 1, number)
}

pub fn instant(number: i8) -> Timestamp {
    Offset::UTC
        .to_timestamp(day(number).at(12, 0, 0, 0))
        .unwrap()
}

/// A voter key made of one repeated hex digit.
pub fn voter(digit: char) -> VoterKey {
    VoterKey::from_hex(&digit.to_string().repeat(64)).unwrap()
}

pub fn id(value: &str) -> CandidateId {
    CandidateId::new(value)
}

/// A vote for a candidate, as a choice.
pub fn choice(value: &str) -> Choice {
    Choice::Candidate(id(value))
}

pub async fn add_candidate(pool: &PgPool, value: &str, born: i16) {
    upsert_candidate(
        pool,
        &CandidateRecord {
            id: id(value),
            name: value.to_owned(),
            sex: "M".to_owned(),
            birth_date: civil::date(born, 1, 1),
            party: "Parti".to_owned(),
            program_url: "programme".to_owned(),
        },
    )
    .await
    .unwrap();
}

pub async fn add_voter(pool: &PgPool, digit: char) -> VoterKey {
    let key = voter(digit);
    ensure_voter(pool, &key, day(1)).await.unwrap();
    key
}

pub async fn vote(pool: &PgPool, key: &VoterKey, on: i8, round: Round, candidate: &str) {
    cast(pool, key, on, round, &choice(candidate)).await;
}

pub async fn vote_blank(pool: &PgPool, key: &VoterKey, on: i8, round: Round) {
    cast(pool, key, on, round, &Choice::Blank).await;
}

async fn cast(pool: &PgPool, key: &VoterKey, on: i8, round: Round, choice: &Choice) {
    record_vote(
        pool,
        &NewVote {
            voter: key,
            day: day(on),
            round,
            choice,
            at: instant(on),
        },
    )
    .await
    .unwrap();
}
