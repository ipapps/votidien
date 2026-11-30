#!/bin/sh
# Saves the database once a day, after the evening closing. The dump is
# encrypted on the way out with a public key: this machine cannot read its own
# backups, and nothing readable ever touches a disk.
#
# Usage: backup.sh       waits for the time of the day, for ever
#        backup.sh now   saves once and stops

set -eu -o pipefail

export HOME=/work
# The remote is described by the RCLONE_CONFIG_OFFSITE_* variables.
export RCLONE_CONFIG=/dev/null

# The credentials of this machine can neither read nor list, so rclone must
# not look at what it just wrote. Each part is still checked on arrival.
send() {
  rclone copyto "$1" "offsite:$BACKUP_BUCKET/$2" \
    --s3-no-check-bucket --s3-no-head --no-check-dest --retries 3 --stats 0
}

save() {
  name="votidien-$(date -u +%Y-%m-%dT%H%M%SZ).dump.age"
  file="/work/$name"
  trap 'rm -f "$file"' EXIT

  # pipefail: a dump that breaks halfway stops everything, so a truncated file
  # is never sent as if it were a backup.
  pg_dump --format=custom | age --recipient "$BACKUP_RECIPIENT" --output "$file"
  send "$file" "$name"

  bytes=$(stat -c %s "$file")
  psql --quiet --no-psqlrc --set=ON_ERROR_STOP=1 --command="
    INSERT INTO backup_runs (day, finished_at, bytes)
    VALUES ((now() AT TIME ZONE 'Europe/Paris')::date, now(), $bytes)
    ON CONFLICT (day) DO UPDATE
      SET finished_at = EXCLUDED.finished_at, bytes = EXCLUDED.bytes"
  echo "Sauvegarde envoyée : $name ($bytes octets)"
}

# The database gives the time, so the clock of this image does not matter, and
# a restart after the hour still saves the day.
is_due() {
  [ "$(psql --tuples-only --no-align --no-psqlrc --command="
    SELECT (now() AT TIME ZONE 'Europe/Paris')::time >= '$BACKUP_AT'
       AND NOT EXISTS (
         SELECT 1 FROM backup_runs
         WHERE day = (now() AT TIME ZONE 'Europe/Paris')::date)")" = "t" ]
}

if [ "${1:-}" = "now" ]; then
  save
  exit 0
fi

while true; do
  # A child process, because `set -e` stops working inside an `if`.
  if is_due && ! "$0" now; then
    echo "Sauvegarde échouée : nouvel essai dans 10 minutes" >&2
  fi
  sleep 600
done
