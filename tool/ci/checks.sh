#!/usr/bin/env bash
# Formatting, static analysis and tests. Run from the project root.
# Used by .github/workflows/android-build.yml; also works locally.
#
# All three checks always run, so one CI run reports every problem. On CI,
# problems are also written to the run's Summary page and shown as
# annotations, so they can be read without opening the logs.
set -uo pipefail

SUMMARY="${GITHUB_STEP_SUMMARY:-/dev/null}"
LOGS="${RUNNER_TEMP:-/tmp}/booknook-checks"
mkdir -p "$LOGS"
failed=0

if command -v apt-get >/dev/null 2>&1 && [ -n "${CI:-}" ]; then
  # The database tests use the system SQLite library.
  sudo apt-get update -q >/dev/null && sudo apt-get install -y -q libsqlite3-dev >/dev/null
fi

flutter --version
if ! flutter pub get 2>&1 | tee "$LOGS/pub.txt"; then
  {
    echo "## ❌ flutter pub get failed"
    echo '```'
    tail -n 40 "$LOGS/pub.txt"
    echo '```'
  } >> "$SUMMARY"
  exit 1
fi

echo "::group::dart format"
if ! dart format --output=none --set-exit-if-changed . 2>&1 | tee "$LOGS/format.txt"; then
  failed=1
  {
    echo "## ❌ Formatting"
    echo '```'
    grep -E '^Changed ' "$LOGS/format.txt" | head -n 40
    echo '```'
  } >> "$SUMMARY"
fi
echo "::endgroup::"

echo "::group::flutter analyze"
if ! flutter analyze 2>&1 | tee "$LOGS/analyze.txt"; then
  failed=1
  # Lines look like: "  error • Message • lib/file.dart:12:5 • rule_name"
  grep -E '^\s*(error|warning|info) • ' "$LOGS/analyze.txt" > "$LOGS/issues.txt" || true
  {
    echo "## ❌ Analyzer: $(wc -l < "$LOGS/issues.txt") issue(s)"
    echo '```'
    sed -E 's/^\s+//' "$LOGS/issues.txt" | head -n 150
    echo '```'
  } >> "$SUMMARY"
  while IFS= read -r line; do
    level=$(echo "$line" | sed -E 's/^\s*(error|warning|info) • .*/\1/')
    rest=$(echo "$line" | sed -E 's/^\s*(error|warning|info) • //')
    location=$(echo "$rest" | grep -oE '[^ ]+\.dart:[0-9]+:[0-9]+' | head -n 1)
    file=${location%%:*}
    pos=${location#*:}
    lineno=${pos%%:*}
    [ "$level" = info ] && level=warning
    echo "::$level file=$file,line=$lineno::$rest"
  done < <(head -n 40 "$LOGS/issues.txt")
fi
echo "::endgroup::"

echo "::group::flutter test"
if ! flutter test 2>&1 | tee "$LOGS/test.txt"; then
  failed=1
  {
    echo "## ❌ Tests"
    echo '```'
    grep -E 'Error:|error:|Expected:|Actual:|Which:|FAILED|\[E\]|Failed to load|The following' "$LOGS/test.txt" | head -n 120
    echo '...'
    tail -n 25 "$LOGS/test.txt"
    echo '```'
  } >> "$SUMMARY"
fi
echo "::endgroup::"

if [ "$failed" -eq 0 ]; then
  echo "## ✅ Format, analyze and test passed" >> "$SUMMARY"
fi
exit "$failed"
