-- Voting from the website has its own switch, closed until someone opens it.
ALTER TABLE app_settings ADD COLUMN web_open BOOLEAN NOT NULL DEFAULT false;

-- How much the website is used each day, so that a wave shows the same day.
-- Totals only: no voter, no candidate and no hour.
CREATE TABLE web_days (
    day                DATE   PRIMARY KEY, -- Europe/Paris
    sign_ins           BIGINT NOT NULL,
    first_round_votes  BIGINT NOT NULL,
    second_round_votes BIGINT NOT NULL
);
