-- The renewals that a round closing on this day would cast, for those who do not
-- vote themselves. The closing and the live count of voters both read it, so
-- they can never disagree. `on_ballot` lists the candidates of a duel, or is
-- null when every active candidate stands. A blank vote is on every ballot.
CREATE FUNCTION due_renewals(on_day DATE, on_ballot TEXT[])
RETURNS TABLE (voter_key CHAR(64), candidate_id TEXT)
LANGUAGE sql STABLE
AS $$
    SELECT r.voter_key, r.candidate_id
    FROM renewals r
    LEFT JOIN candidates c ON c.id = r.candidate_id
    WHERE r.ends_on >= on_day
      AND (r.candidate_id IS NULL
           OR (c.active AND (on_ballot IS NULL OR r.candidate_id = ANY(on_ballot))))
$$;
