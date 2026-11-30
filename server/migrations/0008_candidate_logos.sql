-- Party logos follow the photos: the public directory can always be rebuilt
-- from the database, and the backups cover them.
CREATE TABLE candidate_logos (
    candidate_id TEXT  PRIMARY KEY REFERENCES candidates (id),
    image        BYTEA NOT NULL
);
