-- Renewed votes now count in the shifts, so their index reads every first-round
-- vote. See ADR 0017.
DROP INDEX votes_direct_first_round;

CREATE INDEX votes_first_round ON votes (voter_key, day DESC, candidate_id)
    WHERE round = 1;
