# Android build

Target: `com.devsquadsolutions.fleet_system`, minSdk from Flutter defaults
(24+ recommended for SQLCipher and WebRTC), Java/Kotlin 17.

## Status
`flutter build apk --release --target-platform android-arm64` fails here with
`No Android SDK found`, and this box has JDK 11 and 1 CPU / 1 GB RAM, which is
below a practical Gradle build. Use `tool/build_android.sh`, which installs JDK
17 requirements, the SDK packages and runs the build on a machine with >= 8 GB
RAM.

Not built in this environment: no Android SDK, and the container has a single
core and 1 GB of RAM, which is below a practical Gradle build. The project is
configured by `flutter create` and compiles under `flutter analyze`.

## Steps on a build machine
```
flutter pub get
flutter build apk --debug
flutter build apk --release     # requires signing config
flutter build appbundle         # AAB for Play
```
Signing: create a keystore, add `key.properties`, reference it from
`android/app/build.gradle.kts`, and never commit the keystore or passwords.
Required permissions to verify at build time: camera (fuel/receipt photos),
notifications, internet, foreground service for tracking, and no background
location unless justified.

## Honest limits
A successful Android build says nothing about iOS. Physical device tests are
required for background behaviour, GPS polling and WebRTC.
