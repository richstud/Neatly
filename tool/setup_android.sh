#!/usr/bin/env bash
# Generates the Android Gradle setup from the installed Flutter's own template
# (so Gradle/AGP/Kotlin versions always match Flutter), then applies Neatly's settings.
# Our manifest, Kotlin code and resources in android/app/src are kept as they are.
set -euo pipefail
cd "$(dirname "$0")/.."

TPL="$(mktemp -d)/tpl"
flutter create --platforms=android --org com.growwww --project-name neatly "$TPL" >/dev/null

cp "$TPL/android/settings.gradle.kts" android/
cp "$TPL/android/build.gradle.kts" android/
cp "$TPL/android/gradle.properties" android/
mkdir -p android/gradle/wrapper
cp "$TPL"/android/gradle/wrapper/* android/gradle/wrapper/
cp "$TPL"/android/gradlew* android/ 2>/dev/null || true
cp "$TPL/android/app/build.gradle.kts" android/app/build.gradle.kts
# default resources the template references (night theme etc.) – never overwrite ours
cp -rn "$TPL"/android/app/src/main/res/* android/app/src/main/res/ 2>/dev/null || true

python3 tool/patch_gradle.py android/app/build.gradle.kts
echo "Android setup ready (Gradle: $(grep distributionUrl android/gradle/wrapper/gradle-wrapper.properties | sed 's/.*gradle-//'))"
