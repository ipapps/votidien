#!/usr/bin/env bash
# Mutation tests, too slow for every task: run before each release.
# Justified equivalent mutants and the lint cap are in .cargo/mutants.toml.

cd "$(dirname "$0")/.." || exit 1

export PATH="$HOME/.cargo/bin:/opt/homebrew/opt/rustup/bin:/opt/homebrew/bin:$PATH"
export DATABASE_URL="postgres://votidien:votidien@127.0.0.1:55432/votidien"

docker compose -f compose.check.yml up --detach --wait --quiet-pull || exit 1
cargo sqlx migrate run --source migrations || exit 1
# One job only: sqlx::test names each test database after the test path, so
# two jobs running the same test against this one PostgreSQL break each other,
# and a mutant that should survive is wrongly counted as caught.
exec cargo mutants --workspace --exclude 'crates/api/src/main.rs' --jobs 1
