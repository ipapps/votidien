#!/usr/bin/env bash
# The monthly drill, from a Mac: restores the latest backup into a throwaway
# database, prints what it holds, then deletes everything. A backup only counts
# once it has been restored.
#
# Reads BACKUP_KEYS/backup.env and BACKUP_KEYS/backup-key.txt, by default in
# ~/.votidien. Neither ever lives on the VPS.

cd "$(dirname "$0")/.." || exit 1
export PATH="/opt/homebrew/bin:$PATH"

export BACKUP_KEYS="${BACKUP_KEYS:-$HOME/.votidien}"
if [ ! -f "$BACKUP_KEYS/backup.env" ] || [ ! -f "$BACKUP_KEYS/backup-key.txt" ]; then
  echo "Il manque $BACKUP_KEYS/backup.env ou $BACKUP_KEYS/backup-key.txt."
  exit 1
fi
set -a
# shellcheck source=/dev/null
. "$BACKUP_KEYS/backup.env"
set +a

compose=(docker compose -f compose.backup-drill.yml)
trap '"${compose[@]}" --profile jobs down --volumes --timeout 1 >/dev/null 2>&1' EXIT

"${compose[@]}" --profile jobs build --quiet restore || exit 1
"${compose[@]}" up --detach --wait --quiet-pull db >/dev/null 2>&1 || exit 1
if "${compose[@]}" run --rm -T restore 2> >(grep -v ' Container ' >&2); then
  echo "Test réussi : cette sauvegarde est restaurable."
else
  echo "TEST ÉCHOUÉ : la sauvegarde n'a pas pu être restaurée."
  exit 1
fi
