#!/usr/bin/env bash
# Builds release APKs into dist/:
#   BookNook-v<version>-arm64.apk, -armv7.apk and -universal.apk
# Release signing comes from these environment variables (GitHub Secrets):
#   ANDROID_KEYSTORE_BASE64, ANDROID_KEYSTORE_PASSWORD,
#   ANDROID_KEY_ALIAS, ANDROID_KEY_PASSWORD
# Without them the APKs are signed with a temporary debug key.
set -euo pipefail

# Recent Android build tools need Java 21. GitHub's Ubuntu runners ship it
# preinstalled; use it when available.
if [ -n "${JAVA_HOME_21_X64:-}" ] && [ -d "$JAVA_HOME_21_X64" ]; then
  export JAVA_HOME="$JAVA_HOME_21_X64"
  export PATH="$JAVA_HOME/bin:$PATH"
  # Make sure Flutter hands this JDK to Gradle.
  flutter config --jdk-dir="$JAVA_HOME" >/dev/null
fi
java -version 2>&1 | head -n 1 || true

VERSION=$(grep -m1 '^version:' pubspec.yaml | sed 's/version:[[:space:]]*//' | cut -d+ -f1 | tr -d '[:space:]')
BUILD=$(grep -m1 '^version:' pubspec.yaml | cut -d+ -f2 | tr -d '[:space:]')
echo "Building BookNook v$VERSION (build $BUILD)"
if [ -n "${GITHUB_OUTPUT:-}" ]; then
  echo "version=$VERSION" >> "$GITHUB_OUTPUT"
  echo "build=$BUILD" >> "$GITHUB_OUTPUT"
fi

cleanup() { rm -f android/key.properties android/app/release-keystore.jks; }
trap cleanup EXIT

if [ -n "${ANDROID_KEYSTORE_BASE64:-}" ]; then
  echo "$ANDROID_KEYSTORE_BASE64" | base64 --decode > android/app/release-keystore.jks
  {
    echo "storeFile=release-keystore.jks"
    echo "storePassword=${ANDROID_KEYSTORE_PASSWORD}"
    echo "keyAlias=${ANDROID_KEY_ALIAS}"
    echo "keyPassword=${ANDROID_KEY_PASSWORD}"
  } > android/key.properties
  echo "Release signing configured."
else
  echo "::warning::No signing secrets set. These APKs use a temporary debug key: fine for testing, but each build has a different key, so installing a newer build means uninstalling first."
fi

flutter pub get
bash tool/ci/prepare_android.sh
rm -rf dist && mkdir -p dist
OUT=build/app/outputs/flutter-apk

LOG="${RUNNER_TEMP:-/tmp}/booknook-build.txt"

# Runs a build and, if it fails, copies the important error lines to the
# run's Summary page and to annotations.
run_build() {
  if ! "$@" 2>&1 | tee "$LOG"; then
    {
      echo "## ❌ APK build failed"
      echo '```'
      grep -E '\.dart:[0-9]+:[0-9]+: Error|Error: |e: |error:|What went wrong|FAILURE|Exception|> ' "$LOG" | head -n 120
      echo '```'
    } >> "${GITHUB_STEP_SUMMARY:-/dev/null}"
    grep -oE '[^ ]+\.dart:[0-9]+:[0-9]+: Error: .*' "$LOG" | head -n 40 | while IFS= read -r line; do
      file=${line%%:*}
      rest=${line#*:}
      lineno=${rest%%:*}
      echo "::error file=$file,line=$lineno::${line#*Error: }"
    done
    exit 1
  fi
}

run_build flutter build apk --release --split-per-abi \
  --target-platform android-arm,android-arm64 \
  --split-debug-info=build/debug-info
cp "$OUT/app-arm64-v8a-release.apk" "dist/BookNook-v$VERSION-arm64.apk"
cp "$OUT/app-armeabi-v7a-release.apk" "dist/BookNook-v$VERSION-armv7.apk"

run_build flutter build apk --release --split-debug-info=build/debug-info
cp "$OUT/app-release.apk" "dist/BookNook-v$VERSION-universal.apk"

ls -lh dist
if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  {
    echo "## BookNook v$VERSION (build $BUILD)"
    echo ""
    echo "| APK | Size |"
    echo "|---|---|"
    for f in dist/*.apk; do
      echo "| $(basename "$f") | $(du -h "$f" | cut -f1) |"
    done
  } >> "$GITHUB_STEP_SUMMARY"
fi
