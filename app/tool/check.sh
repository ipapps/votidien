#!/usr/bin/env bash
# The single quality gate, shared by humans and Claude's hooks.
# Every step runs, so one pass reports every failure. Exit 1 if any step fails.

cd "$(dirname "$0")/.." || exit 1

status=0
step() {
  echo "== $1"
  shift
  "$@" || status=1
}

step format dart format --output=none --set-exit-if-changed lib test tool
step analyze flutter analyze --fatal-infos
# stdin is closed so bloc's update prompt cannot wait for an answer.
step bloc-lint dart run bloc_tools:bloc lint lib </dev/null
step architecture dart run tool/check_architecture.dart
step test flutter test --coverage
step coverage dart run tool/check_coverage.dart

exit "$status"
