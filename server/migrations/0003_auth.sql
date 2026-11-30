-- One-time challenges for the device attestation. Not linked to anyone.
CREATE TABLE auth_challenges (
    value      TEXT        PRIMARY KEY,
    expires_at TIMESTAMPTZ NOT NULL
);

-- Settings changed from the back-office.
CREATE TABLE app_settings (
    only_row BOOLEAN PRIMARY KEY DEFAULT TRUE CHECK (only_row),
    paused   BOOLEAN NOT NULL DEFAULT FALSE
);

INSERT INTO app_settings DEFAULT VALUES;
