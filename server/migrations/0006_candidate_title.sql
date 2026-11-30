-- The title shown on the evening of a win. Grammar cannot be guessed from a name.
ALTER TABLE candidates
    ADD COLUMN title TEXT NOT NULL DEFAULT 'Président'
    CHECK (title IN ('Président', 'Présidente'));
