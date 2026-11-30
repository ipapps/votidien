#!/usr/bin/env bash
# Starts everything the app needs on this machine, with fictional candidates
# and fourteen fictional days of votes. Nothing here is a real result.
#
# Usage, from server/: tool/local.sh
# Or tool/local.sh <loader>: once the server answers, <loader> is sourced
# instead of the fictional candidates and votes. It can use the functions
# below, and the server runs until Ctrl-C.
# The app then runs with: flutter run -t lib/main_test.dart
# Move the clock with: curl -d 2027-01-12T16:59:50Z http://127.0.0.1:3000/local/time

cd "$(dirname "$0")/.." || exit 1

export PATH="$HOME/.cargo/bin:/opt/homebrew/opt/rustup/bin:/opt/homebrew/bin:$PATH"
export DATABASE_URL="postgres://votidien:votidien@127.0.0.1:55432/votidien"
export PUBLIC_DIR="$PWD/target/local-public"

compose="docker compose -f compose.check.yml"
sql() { $compose exec -T db psql -q -v ON_ERROR_STOP=1 -U votidien -d votidien "$@"; }
set_time() { curl -sf -d "$1" http://127.0.0.1:3000/local/time; }
publish() { curl -sf -o /dev/null -X POST -H 'Host: localhost' http://127.0.0.1:3001/publish; }

wait_for_closure() {
  until [ "$(sql -tAc "SELECT count(*) FROM round_closures WHERE day = '$1' AND round = $2")" = "1" ]; do
    sleep 0.2
  done
}

# The fourteen days before Tuesday 12 January 2027, each closed in turn, with
# the votes of seed_first_round and seed_second_round.
seed_days() {
  for offset in $(seq 14 -1 1); do
    day=$(date -j -v-"$offset"d -f %Y-%m-%d 2027-01-12 +%Y-%m-%d)
    set_time "${day}T16:59:00Z"
    sql -c "SELECT seed_first_round('$day', $offset)" >/dev/null
    set_time "${day}T17:00:00Z"
    wait_for_closure "$day" 1
    sql -c "SELECT seed_second_round('$day', $offset)" >/dev/null
    set_time "${day}T19:00:00Z"
    wait_for_closure "$day" 2
  done
}

$compose down --volumes --timeout 1 2>/dev/null
$compose up --detach --wait --quiet-pull || exit 1
rm -rf "$PUBLIC_DIR"
mkdir -p "$PUBLIC_DIR/v1"

SQLX_OFFLINE=true cargo build --package api --example local || exit 1
trap 'kill $(jobs -p) 2>/dev/null' EXIT
target/debug/examples/local &

until curl -sf http://127.0.0.1:3000/health >/dev/null; do sleep 0.2; done

if [ -n "${1:-}" ]; then
  # shellcheck source=/dev/null
  . "$1" || exit 1
  wait
  exit
fi

sql -f - <tool/local_seed.sql || exit 1
seed_days
set_time 2027-01-12T08:00:00Z
publish || exit 1
echo "Prêt : mardi 12 janvier 2027, 9:00. Ctrl-C pour tout arrêter."
wait
