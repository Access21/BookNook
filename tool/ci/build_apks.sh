#!/usr/bin/env bash
# Builds release APKs into dist/:
#   BookNook-v<version>-arm64.apk, -armv7.apk and -universal.apk
# Release signing comes from GitHub Secrets (environment variables):
#   * ANDROID_KEYSTORE_PASSWORD alone: BookNook's permanent key is made from
#     it by tool/ci/signing_key.py (same secret, same key, every build).
#   * ANDROID_KEYSTORE_BASE64 + ANDROID_KEYSTORE_PASSWORD + ANDROID_KEY_ALIAS
#     + ANDROID_KEY_PASSWORD: a keystore file of your own.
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

cleanup() {
  rm -f android/key.properties android/app/release-keystore.jks \
    android/app/release-keystore.p12
}
trap cleanup EXIT

summary() { echo "$*" >> "${GITHUB_STEP_SUMMARY:-/dev/null}"; }

# Installs the `cryptography` package for tool/ci/signing_key.py and prints
# the Python to run it with.
signing_python() {
  local venv="${RUNNER_TEMP:-/tmp}/booknook-signing"
  if python3 -m venv "$venv" >/dev/null 2>&1 &&
    "$venv/bin/pip" install --quiet --disable-pip-version-check \
      'cryptography>=44' >/dev/null 2>&1; then
    echo "$venv/bin/python"
    return 0
  fi
  python3 -m pip install --quiet --user --break-system-packages \
    --disable-pip-version-check 'cryptography>=44' >/dev/null 2>&1 || true
  echo python3
}

SIGNING="temporary"
if [ -n "${ANDROID_KEYSTORE_BASE64:-}" ]; then
  # A keystore file of your own (all four ANDROID_* secrets).
  echo "$ANDROID_KEYSTORE_BASE64" | base64 --decode > android/app/release-keystore.jks
  {
    echo "storeFile=release-keystore.jks"
    echo "storePassword=${ANDROID_KEYSTORE_PASSWORD}"
    echo "keyAlias=${ANDROID_KEY_ALIAS}"
    echo "keyPassword=${ANDROID_KEY_PASSWORD}"
  } > android/key.properties
  SIGNING="keystore"
  echo "Release signing configured from your keystore."
elif [ -n "${ANDROID_KEYSTORE_PASSWORD:-}" ]; then
  # Only the password secret: BookNook makes its permanent key from it.
  # The same secret gives the same key on every build.
  STORE_PASSWORD=$(openssl rand -hex 24)
  PYTHON=$(signing_python)
  SIGN_LOG="${RUNNER_TEMP:-/tmp}/booknook-signing.txt"
  if ! FINGERPRINT=$(BOOKNOOK_SIGNING_SECRET="$ANDROID_KEYSTORE_PASSWORD" \
    BOOKNOOK_STORE_PASSWORD="$STORE_PASSWORD" \
    "$PYTHON" tool/ci/signing_key.py android/app/release-keystore.p12 \
    2> "$SIGN_LOG"); then
    REASON=$(tail -n 1 "$SIGN_LOG")
    summary "## ❌ Signing key not created"
    summary ""
    summary "${REASON:-Unknown error}"
    summary ""
    summary "If it says the secret is too short: update ANDROID_KEYSTORE_PASSWORD (Settings → Secrets and variables → Actions) to at least 20 characters, then run the build again."
    echo "::error::Could not create the signing key: ${REASON:-unknown error}"
    exit 1
  fi
  {
    echo "storeFile=release-keystore.p12"
    echo "storePassword=${STORE_PASSWORD}"
    echo "storeType=pkcs12"
    echo "keyAlias=booknook"
    echo "keyPassword=${STORE_PASSWORD}"
  } > android/key.properties
  SIGNING="permanent"
  echo "Release signing configured with your permanent BookNook key."
  echo "Certificate SHA-256: $FINGERPRINT"
else
  echo "::warning::No signing secret set. These APKs use a temporary key, so installing the next build means uninstalling this one first (which deletes the app's data). Add the ANDROID_KEYSTORE_PASSWORD secret to keep data between updates (see README)."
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
    echo ""
    case "$SIGNING" in
      permanent)
        echo "🔑 Signed with your permanent BookNook key. Future builds install over this one and keep your books."
        echo ""
        echo "Certificate SHA-256 ends in \`${FINGERPRINT: -11}\` (the same on every build)."
        ;;
      keystore)
        echo "🔑 Signed with your own keystore."
        ;;
      *)
        echo "⚠️ Temporary key: installing the next build means uninstalling this one first, which deletes the app's data. Add the ANDROID_KEYSTORE_PASSWORD secret to fix this (see README)."
        ;;
    esac
  } >> "$GITHUB_STEP_SUMMARY"
fi
