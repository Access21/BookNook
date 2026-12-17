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
# Errors and warnings fail the check. Infos (style hints, deprecation
# notices) are listed on the Summary page but do not block the build.
analyze_ok=1
flutter analyze --no-fatal-infos 2>&1 | tee "$LOGS/analyze.txt" || analyze_ok=0
# Lines look like: "  error • Message • lib/file.dart:12:5 • rule_name"
grep -E '^\s*(error|warning|info) • ' "$LOGS/analyze.txt" > "$LOGS/issues.txt" || true
issues=$(wc -l < "$LOGS/issues.txt" | tr -d ' ')
if [ "$analyze_ok" -eq 0 ] || [ "$issues" -gt 0 ]; then
  if [ "$analyze_ok" -eq 0 ]; then
    failed=1
    echo "## ❌ Analyzer: $issues issue(s)" >> "$SUMMARY"
  else
    echo "## ℹ️ Analyzer notes: $issues (not blocking)" >> "$SUMMARY"
  fi
  {
    echo '```'
    # Errors and warnings first, then one line per distinct info message.
    grep -E '^\s*(error|warning) • ' "$LOGS/issues.txt" | sed -E 's/^\s+//' | head -n 120
    grep -E '^\s*info • ' "$LOGS/issues.txt" | sed -E 's/^\s+//' | awk -F' • ' '!seen[$2]++' | head -n 30
    echo '```'
  } >> "$SUMMARY"
  while IFS= read -r line; do
    level=$(echo "$line" | sed -E 's/^\s*(error|warning|info) • .*/\1/')
    rest=$(echo "$line" | sed -E 's/^\s*(error|warning|info) • //')
    location=$(echo "$rest" | grep -oE '[^ ]+\.dart:[0-9]+:[0-9]+' | head -n 1)
    file=${location%%:*}
    pos=${location#*:}
    lineno=${pos%%:*}
    [ "$level" = info ] && level=notice
    echo "::$level file=$file,line=$lineno::$rest"
  done < <(grep -E '^\s*(error|warning) • ' "$LOGS/issues.txt" | head -n 40)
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
