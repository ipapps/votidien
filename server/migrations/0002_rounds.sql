-- A round is closed once. The marker exists even when nobody voted.
CREATE TABLE round_closures (
    day       DATE        NOT NULL,
    round     SMALLINT    NOT NULL CHECK (round IN (1, 2)),
    closed_at TIMESTAMPTZ NOT NULL,
    PRIMARY KEY (day, round)
);

-- Totals outlive the individual votes, which are erased after the election.
CREATE TABLE round_results (
    day           DATE     NOT NULL,
    round         SMALLINT NOT NULL CHECK (round IN (1, 2)),
    candidate_id  TEXT     NOT NULL REFERENCES candidates (id),
    direct_votes  BIGINT   NOT NULL,
    renewed_votes BIGINT   NOT NULL,
    PRIMARY KEY (day, round, candidate_id)
);

-- The daily second round, fixed when the first round closes.
CREATE TABLE duels (
    day       DATE PRIMARY KEY,
    first_id  TEXT NOT NULL REFERENCES candidates (id),
    second_id TEXT NOT NULL REFERENCES candidates (id),
    CHECK (first_id <> second_id)
);

-- The two real finalists, entered in the back-office after the real first round.
CREATE TABLE finalists (
    only_row  BOOLEAN PRIMARY KEY DEFAULT TRUE CHECK (only_row),
    first_id  TEXT NOT NULL REFERENCES candidates (id),
    second_id TEXT NOT NULL REFERENCES candidates (id),
    CHECK (first_id <> second_id)
);
