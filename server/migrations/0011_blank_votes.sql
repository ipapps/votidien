-- A blank vote, direct or renewed, has no candidate: see ADR 0050. The foreign
-- keys still hold every vote that names one.
ALTER TABLE votes ALTER COLUMN candidate_id DROP NOT NULL;
ALTER TABLE renewals ALTER COLUMN candidate_id DROP NOT NULL;

-- The blanks of a closed round, kept apart from the candidates' totals. Like
-- them, they outlive the individual votes.
CREATE TABLE round_blanks (
    day           DATE     NOT NULL,
    round         SMALLINT NOT NULL CHECK (round IN (1, 2)),
    direct_votes  BIGINT   NOT NULL,
    renewed_votes BIGINT   NOT NULL,
    PRIMARY KEY (day, round)
);
