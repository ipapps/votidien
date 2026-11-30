-- Votes are pseudonymous, never anonymous: see docs/architecture.md, section 4.
-- No column here holds an email, a name, a Google or Apple identifier or an IP address.

CREATE TABLE voters (
    voter_key  CHAR(64) PRIMARY KEY, -- HMAC-SHA256(VOTER_SECRET, "google:<sub>" or "apple:<sub>")
    first_seen DATE     NOT NULL
);

CREATE TABLE candidates (
    id          TEXT    PRIMARY KEY,
    name        TEXT    NOT NULL,
    birth_date  DATE    NOT NULL, -- breaks ties: the oldest candidate wins
    party       TEXT    NOT NULL,
    photo_url   TEXT    NOT NULL,
    program_url TEXT    NOT NULL,
    active      BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE TABLE votes (
    voter_key    CHAR(64)    NOT NULL REFERENCES voters (voter_key) ON DELETE CASCADE,
    day          DATE        NOT NULL, -- Europe/Paris
    round        SMALLINT    NOT NULL CHECK (round IN (1, 2)),
    candidate_id TEXT        NOT NULL REFERENCES candidates (id),
    voted_at     TIMESTAMPTZ NOT NULL,
    origin       TEXT        NOT NULL CHECK (origin IN ('direct', 'renewed')),
    PRIMARY KEY (voter_key, day, round)
);

CREATE INDEX votes_by_round ON votes (day, round, candidate_id);

CREATE TABLE renewals (
    voter_key    CHAR(64) PRIMARY KEY REFERENCES voters (voter_key) ON DELETE CASCADE,
    candidate_id TEXT     NOT NULL REFERENCES candidates (id),
    ends_on      DATE     NOT NULL
);
