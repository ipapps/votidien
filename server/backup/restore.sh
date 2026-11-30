#!/bin/sh
# Puts a backup back into a database without votes.
#
# Usage: restore.sh [file name]
# Without a name, it takes the most recent backup. BACKUP_IDENTITY is the path
# of the private key, which never lives on the VPS. This remote needs read
# access, which the daily backup does not have.

set -eu -o pipefail

export HOME=/work
export RCLONE_CONFIG=/dev/null

query() {
  psql --tuples-only --no-align --no-psqlrc --set=ON_ERROR_STOP=1 --command="$1"
}

# Nothing here may ever overwrite votes: replacing a live database starts with
# someone deleting it, on purpose.
if [ "$(query "SELECT to_regclass('public.votes') IS NOT NULL")" = "t" ] &&
  [ "$(query "SELECT EXISTS (SELECT 1 FROM votes)")" = "t" ]; then
  echo "Restauration refusée : cette base contient déjà des votes." >&2
  exit 1
fi

# Only the backups count: a stray file must never pass for the latest one.
name="${1:-$(rclone lsf "offsite:$BACKUP_BUCKET" --s3-no-check-bucket \
  --include 'votidien-*.dump.age' | sort | tail -n 1)}"
if [ -z "$name" ]; then
  echo "Restauration impossible : aucune sauvegarde trouvée." >&2
  exit 1
fi

file="/work/$name"
trap 'rm -f "$file"' EXIT
rclone copyto "offsite:$BACKUP_BUCKET/$name" "$file" --s3-no-check-bucket

age --decrypt --identity "$BACKUP_IDENTITY" "$file" |
  pg_restore --clean --if-exists --no-owner --exit-on-error --single-transaction \
    --dbname="$PGDATABASE"

echo "Restaurée : $name"
echo "Votants : $(query "SELECT count(*) FROM voters")"
echo "Votes : $(query "SELECT count(*) FROM votes")"
echo "Dernier jour : $(query "SELECT coalesce(max(day)::text, 'aucun') FROM votes")"
