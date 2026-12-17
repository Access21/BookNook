#!/usr/bin/env bash
# Formatting, static analysis and tests. Run from the project root.
# Used by .github/workflows/android-build.yml; also works locally.
set -euo pipefail

if command -v apt-get >/dev/null 2>&1 && [ -n "${CI:-}" ]; then
  # The database tests use the system SQLite library.
  sudo apt-get update -q && sudo apt-get install -y -q libsqlite3-dev
fi

flutter --version
flutter pub get

echo "::group::dart format"
dart format --output=none --set-exit-if-changed .
echo "::endgroup::"

echo "::group::flutter analyze"
flutter analyze
echo "::endgroup::"

echo "::group::flutter test"
flutter test
echo "::endgroup::"
