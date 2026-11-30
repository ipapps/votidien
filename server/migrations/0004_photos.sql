-- Photos live here so that the public directory can always be rebuilt from
-- the database, and so that the backups cover them.
CREATE TABLE candidate_photos (
    candidate_id TEXT  PRIMARY KEY REFERENCES candidates (id),
    image        BYTEA NOT NULL
);

ALTER TABLE candidates DROP COLUMN photo_url;
