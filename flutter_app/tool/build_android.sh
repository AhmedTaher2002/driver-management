#!/usr/bin/env bash
# Builds a signed-ready release APK (arm64) for Fleet Manager.
# Run on a Linux/macOS machine with at least 8 GB RAM and ~10 GB free disk.
set -euo pipefail

# 1. Java 17 is required by the Android Gradle plugin used by Flutter 3.50.
#    Debian/Ubuntu: sudo apt install openjdk-17-jdk
#    macOS:         brew install openjdk@17
java -version

# 2. Android command-line tools (skip if Android Studio is already installed).
export ANDROID_HOME="${ANDROID_HOME:-$HOME/android-sdk}"
mkdir -p "$ANDROID_HOME/cmdline-tools"
if [ ! -d "$ANDROID_HOME/cmdline-tools/latest" ]; then
  curl -L -o /tmp/cmdline-tools.zip https://dl.google.com/android/repository/commandlinetools-linux-11076708_latest.zip
  unzip -q /tmp/cmdline-tools.zip -d /tmp/cmdline-tools
  mv /tmp/cmdline-tools/cmdline-tools "$ANDROID_HOME/cmdline-tools/latest"
fi
export PATH="$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$PATH"

# 3. SDK packages. compileSdk/targetSdk come from the Flutter defaults; install
#    the current ones and let Gradle complain if a newer one is required.
yes | sdkmanager --licenses >/dev/null
sdkmanager "platform-tools" "platforms;android-36" "build-tools;36.0.0"

# 4. Flutter SDK (skip if flutter is already on PATH).
if ! command -v flutter >/dev/null; then
  git clone --depth 1 -b stable https://github.com/flutter/flutter.git "$HOME/flutter"
  export PATH="$HOME/flutter/bin:$PATH"
fi

# 5. Dependencies and the build.
cd "$(dirname "$0")/.."
flutter pub get
flutter build apk --release --target-platform android-arm64

# 6. Optional: signed release. Create a keystore once, then reference it from
#    android/key.properties (never commit the keystore or the passwords):
#      keytool -genkey -v -keystore ~/fleet-release.jks -keyalg RSA \
#        -keysize 2048 -validity 10000 -alias fleet
#    and in android/app/build.gradle.kts point signingConfigs.release at it.
#
# 7. Output:
#    build/app/outputs/flutter-apk/app-release.apk
#    flutter build appbundle --release  -> build/app/outputs/bundle/release/app-release.aab
