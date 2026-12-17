#!/usr/bin/env bash
# Builds release APKs into dist/:
#   BookNook-v<version>-arm64.apk, -armv7.apk and -universal.apk
# Release signing comes from these environment variables (GitHub Secrets):
#   ANDROID_KEYSTORE_BASE64, ANDROID_KEYSTORE_PASSWORD,
#   ANDROID_KEY_ALIAS, ANDROID_KEY_PASSWORD
# Without them the APKs are signed with a temporary debug key.
set -euo pipefail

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
rm -rf dist && mkdir -p dist
OUT=build/app/outputs/flutter-apk

flutter build apk --release --split-per-abi \
  --target-platform android-arm,android-arm64 \
  --split-debug-info=build/debug-info
cp "$OUT/app-arm64-v8a-release.apk" "dist/BookNook-v$VERSION-arm64.apk"
cp "$OUT/app-armeabi-v7a-release.apk" "dist/BookNook-v$VERSION-armv7.apk"

flutter build apk --release --split-debug-info=build/debug-info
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
