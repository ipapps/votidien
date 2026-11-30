-- The trace of each daily backup, so that the back-office can say when a backup
-- is late. The backup job writes here, and the sizes tell nothing about anybody.
CREATE TABLE backup_runs (
    day         DATE        PRIMARY KEY, -- Europe/Paris
    finished_at TIMESTAMPTZ NOT NULL,
    bytes       BIGINT      NOT NULL
);
