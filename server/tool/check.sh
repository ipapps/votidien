#!/usr/bin/env bash
# The single quality gate of the server.
# Every step runs, so one pass reports every failure. Exit 1 if any step fails.

cd "$(dirname "$0")/.." || exit 1

export PATH="$HOME/.cargo/bin:/opt/homebrew/opt/rustup/bin:/opt/homebrew/bin:$PATH"
export DATABASE_URL="postgres://votidien:votidien@127.0.0.1:55432/votidien"

status=0
step() {
  echo "== $1"
  shift
  "$@" || status=1
}

step database docker compose -f compose.check.yml up --detach --wait --quiet-pull
step migrate cargo sqlx migrate run --source migrations
step sql cargo sqlx prepare --workspace --check -- --all-targets
step format cargo fmt --all --check
step clippy cargo clippy --workspace --all-targets
step dependencies cargo deny check
step coverage cargo llvm-cov --workspace --ignore-filename-regex 'main\.rs$' --fail-under-lines 100

exit "$status"
