#!/usr/bin/env bash
# Generates BookNook's Android Gradle files from the installed Flutter's own
# template, so the Gradle, Android Gradle Plugin and Kotlin versions always
# match what that Flutter version requires.
#
# `flutter create .` only adds files that are missing, so everything kept in
# the repo (AndroidManifest.xml, icons, launch theme, MainActivity.kt and
# booknook.gradle) is left untouched. The application ID comes from
# --org + --project-name: com.access21.booknook. Never change those.
set -euo pipefail

flutter create --platforms=android --org=com.access21 --project-name=booknook .

if [ -f android/app/build.gradle.kts ]; then
  APP=android/app/build.gradle.kts
  LINE='apply(from = "booknook.gradle")'
elif [ -f android/app/build.gradle ]; then
  APP=android/app/build.gradle
  LINE='apply from: "booknook.gradle"'
else
  echo "::error::Flutter did not generate android/app/build.gradle(.kts)."
  exit 1
fi

if ! grep -q 'booknook.gradle' "$APP"; then
  printf '\n// BookNook customisations: lint and release signing (android/app/booknook.gradle)\n%s\n' "$LINE" >> "$APP"
fi

if ! grep -q 'com.access21.booknook' "$APP"; then
  echo "::error::$APP does not use the application ID com.access21.booknook."
  exit 1
fi

echo "Android build files ready:"
grep -hE 'distributionUrl' android/gradle/wrapper/gradle-wrapper.properties || true
grep -hE 'com\.android\.application|org\.jetbrains\.kotlin|kotlin' android/settings.gradle* || true
