#!/usr/bin/env bash
# Mutation tests of the app, too slow for every task: run before each release.
#
# Usage, from app/:
#   tool/mutation.sh                  what changed since the last version tag
#   tool/mutation.sh --all            all of lib/
#   tool/mutation.sh lib/a.dart ...   the files given
#
# A file is mutated again when it changed since the last version, or a test
# that judges it, or a helper of test/helpers/ that such a test imports. A
# change to the rules or to the equivalents mutates all of lib/.
#
# Each file is mutated against its own test, at the same path under test/. A
# part file is mutated against the test of its library, and a file without a
# test of its own against every test file that imports it, never a helper.
# The package of the sign-in of the website is mutated too, each file against
# its own test, in Chrome when that test needs a browser.
#
# The logic takes every rule. The interface, a file that declares a widget, a
# painter or a clipper, and the theme, keeps its numbers and its arithmetic:
# sizes, margins, positions and timings are judged by eye.
#
# Four workers share the files, each on its own copy of app/, so a stopped
# run never leaves a mutant in lib/. Justified equivalent mutants are in
# mutation_equivalents.xml. Each worker writes its log and its reports to
# build/mutation/w<n>/.

cd "$(dirname "$0")/.." || exit 1
app=$(pwd)
workers=4

work=$(mktemp -d) || exit 1
stop() {
  local child
  for child in $(pgrep -P "$1"); do stop "$child"; done
  kill "$1" 2> /dev/null
}
cleanup() {
  local pid
  for pid in $(jobs -p); do stop "$pid"; done
  rm -rf "$work"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

all_files() {
  {
    find lib -name '*.dart' -not -path 'lib/l10n/*' -not -path lib/main.dart
    # The sign-in of the website, in its own package. Its entry only exports,
    # and its exception has nothing to mutate.
    find packages/web_sign_in/lib -name '*.dart' \
      -not -name web_sign_in.dart -not -name apple_window_closed.dart
  } | sort
}

# The test files that judge a file of lib/.
judges() {
  local library=$1 part own
  case "$1" in
    packages/*/lib/*)
      own=$(echo "$1" | sed 's#/lib/#/test/#; s#\.dart$#_test.dart#')
      if [ -f "$own" ]; then echo "$own"; fi
      return
      ;;
  esac
  part=$(sed -n "s/^part of '\(.*\)';\$/\1/p" "$1")
  if [ -n "$part" ]; then library="$(dirname "$1")/$part"; fi
  own=$(echo "$library" | sed 's#^lib/#test/#; s#\.dart$#_test.dart#')
  if [ -f "$own" ]; then
    echo "$own"
  else
    grep -rlF --include='*_test.dart' "'package:votidien/${library#lib/}'" test |
      sort | tr '\n' ' '
  fi
}

if [ "$1" = --all ]; then
  set -- $(all_files)
elif [ $# -eq 0 ]; then
  base=$(git describe --tags --abbrev=0 --match 'v*') || {
    echo "No version tag to start from: run tool/mutation.sh --all" >&2
    exit 1
  }
  changed=$({
    git diff --name-only --relative "$base"
    git ls-files --others --exclude-standard
  } | sort -u)
  rules='tool/mutation\.sh|tool/mutation_rules(_numbers)?\.xml'
  if echo "$changed" | grep -qxE "$rules|mutation_equivalents\.xml"; then
    echo "The rules changed since $base: all of lib/ is mutated."
    set -- $(all_files)
  else
    helpers=$(echo "$changed" | sed -n 's#^test/helpers/##p')
    selected=()
    for src in $(all_files); do
      hit=0
      for file in "$src" $(judges "$src"); do
        if echo "$changed" | grep -qxF "$file"; then hit=1; fi
        for helper in $helpers; do
          if [ "$file" != "$src" ] && grep -qF "helpers/$helper" "$file"; then
            hit=1
          fi
        done
      done
      # A helper of the tests of a package judges all of the package.
      case "$src" in
        packages/*)
          package=${src%%/lib/*}
          if echo "$changed" | grep "^$package/test/" | grep -qv '_test\.dart$'
          then
            hit=1
          fi
          ;;
      esac
      if [ "$hit" -eq 1 ]; then selected+=("$src"); fi
    done
    echo "Since $base: ${#selected[@]} files to mutate."
    if [ "${#selected[@]}" -eq 0 ]; then exit 0; fi
    set -- "${selected[@]}"
  fi
fi

interface='extends (StatelessWidget|StatefulWidget|State<|CustomPainter|CustomClipper<)'
missing=0
: > "$work/plan"
for src in "$@"; do
  if [ ! -f "$src" ]; then
    echo "$src: no such file" >&2
    missing=1
    continue
  fi
  tests=$(judges "$src")
  if [ -z "$tests" ]; then
    echo "$src: no test to judge its mutants" >&2
    missing=1
    continue
  fi
  kind=logic
  if [ "$src" = lib/ui/core/theme.dart ] || grep -qE "$interface" "$src"; then
    kind=interface
  fi
  weight=$(($(wc -l < "$src") * $(echo $tests | wc -w)))
  printf '%s\t%s\t%s\t%s\n' "$weight" "$kind" "$src" "$tests" >> "$work/plan"
done

# The heaviest files first, each to the least loaded worker.
loads=()
for ((w = 0; w < workers; w++)); do loads[w]=0; done
while IFS=$'\t' read -r weight kind src tests; do
  least=0
  for ((w = 1; w < workers; w++)); do
    if [ "${loads[w]}" -lt "${loads[least]}" ]; then least=$w; fi
  done
  loads[least]=$((loads[least] + weight))
  mkdir -p "$work/w$least/configs/$kind"
  # A package runs its own tests, in Chrome when they need a browser.
  dir=. run="$tests"
  case "$src" in
    packages/*)
      dir=${src%%/lib/*}
      run=$(for test in $tests; do printf '%s ' "${test#"$dir"/}"; done)
      if grep -q "@TestOn('browser')" $tests; then
        run="--platform chrome $run"
      fi
      ;;
  esac
  cat > "$work/w$least/configs/$kind/$(echo "$src" | tr '/' '_').xml" <<XML
<?xml version="1.0" encoding="UTF-8"?>
<mutations version="1.2">
  <files><file>$src</file></files>
  <commands>
    <command group="test" expected-return="0" timeout="300" working-directory="$dir">flutter test --no-pub $run</command>
  </commands>
</mutations>
XML
done < <(sort -t$'\t' -k1,1 -rn "$work/plan")

mutate() {
  local configs=$1 out=$2 rule args=()
  shift 2
  [ -d "$configs" ] || return 0
  for rule in "$@"; do args+=(--rules "$rule"); done
  dart run mutation_test "${args[@]}" \
    --rules "$app/mutation_equivalents.xml" \
    --exclude-strings \
    --format all \
    --output "$out" \
    "$configs"/*.xml
}

worker() {
  local dir=$1 out=$2 status=0
  rsync -a --exclude build --exclude .dart_tool --exclude coverage \
    "$app/" "$dir/app/" || return 1
  cd "$dir/app" || return 1
  flutter pub get > /dev/null || return 1
  (cd packages/web_sign_in && flutter pub get > /dev/null) || return 1
  mutate "$dir/configs/logic" "$out/logic" \
    "$app/tool/mutation_rules.xml" "$app/tool/mutation_rules_numbers.xml" ||
    status=1
  mutate "$dir/configs/interface" "$out/interface" \
    "$app/tool/mutation_rules.xml" || status=1
  return "$status"
}

rm -rf "$app/build/mutation"
pids=()
for ((w = 0; w < workers; w++)); do
  [ -d "$work/w$w/configs" ] || continue
  mkdir -p "$app/build/mutation/w$w"
  worker "$work/w$w" "$app/build/mutation/w$w" \
    > "$app/build/mutation/w$w/log.txt" 2>&1 &
  pids+=($!)
done
echo "${#pids[@]} workers: their logs are build/mutation/w*/log.txt."

failed=$missing
for pid in "${pids[@]}"; do wait "$pid" || failed=1; done
for log in "$app"/build/mutation/w*/log.txt; do
  [ -f "$log" ] || continue
  tr '\r' '\n' < "$log" | awk -v name="$(basename "$(dirname "$log")")" '
    /^Total tests:/ { total += $3 }
    /^Undetected Mutations:/ { undetected += $3 }
    END { printf "%s: %d mutants, %d undetected\n", name, total, undetected }'
done
if [ "$failed" -ne 0 ]; then
  echo "Mutants survive, or a worker failed: see build/mutation/." >&2
fi
exit "$failed"
