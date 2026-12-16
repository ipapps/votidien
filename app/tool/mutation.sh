#!/usr/bin/env bash
# Mutation tests of the app, too slow for every task: run before each release.
#
# Usage, from app/: tool/mutation.sh [lib files...]   (all of lib/ by default)
#
# Each file is mutated against its own test, at the same path under test/. A
# part file is mutated against the test of its library, and a file without a
# test of its own against every test that imports it. The run works on a copy
# of app/, so a stopped run never leaves a mutant in lib/. Justified
# equivalent mutants are in mutation_equivalents.xml. The report is written to
# build/mutation/.

cd "$(dirname "$0")/.." || exit 1
app=$(pwd)
work=$(mktemp -d) || exit 1
trap 'rm -rf "$work"' EXIT

rsync -a --exclude build --exclude .dart_tool --exclude coverage ./ "$work/app/" || exit 1
cd "$work/app" || exit 1
flutter pub get > /dev/null || exit 1

if [ $# -eq 0 ]; then
  set -- $(find lib -name '*.dart' -not -path 'lib/l10n/*' -not -path lib/main.dart | sort)
fi

mkdir "$work/configs"
missing=0
for src in "$@"; do
  library=$src
  part=$(sed -n "s/^part of '\(.*\)';\$/\1/p" "$src")
  if [ -n "$part" ]; then library="$(dirname "$src")/$part"; fi
  tests=$(echo "$library" | sed 's#^lib/#test/#; s#\.dart$#_test.dart#')
  if [ ! -f "$tests" ]; then
    tests=$(grep -rlF "'package:votidien/${library#lib/}'" test | sort | tr '\n' ' ')
  fi
  if [ -z "$tests" ]; then
    echo "$src: no test to judge its mutants" >&2
    missing=1
    continue
  fi
  cat > "$work/configs/$(echo "$src" | tr '/' '_').xml" <<XML
<?xml version="1.0" encoding="UTF-8"?>
<mutations version="1.2">
  <files><file>$src</file></files>
  <commands>
    <command group="test" expected-return="0" timeout="300">flutter test --no-pub $tests</command>
  </commands>
</mutations>
XML
done

rm -rf "$app/build/mutation"
dart run mutation_test \
  --rules "$app/tool/mutation_rules.xml" \
  --rules "$app/mutation_equivalents.xml" \
  --exclude-strings \
  --format all \
  --output "$app/build/mutation" \
  "$work"/configs/*.xml
result=$?
[ "$missing" -eq 0 ] || exit 1
exit "$result"
