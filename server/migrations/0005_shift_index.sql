-- Shifts only read first-round direct votes, voter by voter. This index keeps
-- them within the ten seconds allowed after a close, at 3.4 million votes.
CREATE INDEX votes_direct_first_round ON votes (voter_key, day DESC, candidate_id)
    WHERE round = 1 AND origin = 'direct';
