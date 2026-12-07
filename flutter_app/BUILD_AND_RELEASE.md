# Build and release

How the app gets built and, later, how it reaches a phone and a store. The
workflow in `.github/workflows/build.yml` is committed and ready to run, but it
**has never run**: this machine has no Android SDK, no Xcode and no repository
connected to Actions. Treat the first run as a test, not as a release.

## What runs with no accounts and no money

Push the repo to GitHub (private is fine), open **Actions → build → Run
workflow**. Three jobs:

| Job | Runner | Output | Needs |
| --- | --- | --- | --- |
| `test` | ubuntu-latest | `flutter analyze --no-fatal-infos` + `flutter test` (132 tests) | nothing |
| `android-debug-apk` | ubuntu-latest | `fleet-system-debug-apk` artifact: `app-debug.apk`, installable on any Android phone | nothing |
| `ios-archive` | macos-15 | `fleet-system-ios-unsigned-archive` artifact: `Runner.xcarchive` | nothing (unsigned, cannot be installed) |

The debug APK is signed with Flutter's debug key. It installs on a phone for
testing; it cannot go to Play.

The iOS archive is unsigned on purpose: signing needs an Apple account, and an
unsigned archive proves the code compiles and links for a device. It cannot be
installed.

Two more jobs, `android-release-apk` and `ios-testflight`, exist in the file and
skip themselves until their secrets are added. Nothing they need is set up.

Cost note: GitHub Free gives 2,000 Actions minutes a month for private repos,
but macOS minutes are charged at 10× (so a 10-minute iOS job costs 100
minutes). Public repos are free.

## Android release (Play Store)

Needs a keystore you keep, a Google Play developer account (25 USD, one time),
and four repository secrets.

1. Create the keystore once, on a machine you control, and keep the file and
   passwords somewhere safe. Losing it means you can never update the app under
   the same listing again:

   ```
   keytool -genkey -v -keystore upload-keystore.jks -storetype JKS \
     -keyalg RSA -keysize 2048 -validity 10000 -alias upload
   ```

2. Apply this to `android/app/build.gradle.kts`. It is **not applied yet**,
   because it cannot be compiled here. Without it the release build falls back
   to the debug key and Play rejects the upload:

   ```kotlin
   import java.io.FileInputStream
   import java.util.Properties

   val keystoreProperties = Properties()
   val keystorePropertiesFile = rootProject.file("key.properties")
   if (keystorePropertiesFile.exists()) {
       FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
   }
   ```

   inside `android { }`, before `buildTypes`:

   ```kotlin
   signingConfigs {
       if (keystorePropertiesFile.exists()) {
           create("release") {
               keyAlias = keystoreProperties["keyAlias"] as String
               keyPassword = keystoreProperties["keyPassword"] as String
               storeFile = file(keystoreProperties["storeFile"] as String)
               storePassword = keystoreProperties["storePassword"] as String
           }
       }
   }
   ```

   and in `buildTypes.release`, replace the debug line:

   ```kotlin
   signingConfig = if (keystorePropertiesFile.exists())
       signingConfigs.getByName("release") else signingConfigs.getByName("debug")
   ```

3. Add `android/key.properties` and `android/*.jks` to `.gitignore` (already
   covered for `key.properties`; check the keystore).

4. Repository secrets:

   | Secret | Value |
   | --- | --- |
   | `ANDROID_KEYSTORE_BASE64` | `base64 -w0 upload-keystore.jks` |
   | `ANDROID_KEYSTORE_PASSWORD` | the store password |
   | `ANDROID_KEY_ALIAS` | `upload` |
   | `ANDROID_KEY_PASSWORD` | the key password |

5. Run the workflow. `app-release.apk` and `app-release.aab` appear as
   artifacts. Upload the `.aab` in Play Console → Testing → Internal testing.
   Play needs the app's Data safety form, privacy policy (PRIVACY.md is a start,
   it has to be hosted at a URL) and content rating before any track goes live.

## iOS to TestFlight

Needs the paid Apple Developer Program (99 USD a year), a Mac-free path is
possible with the workflow, but every certificate step below happens in the
Apple account first.

1. Enrol in the Apple Developer Program. Note the **Team ID** (10 characters).
2. Register the bundle id `com.devsquadsolutions.fleetSystem` in Certificates,
   Identifiers & Profiles. Turn on nothing extra yet: background location is
   declared in Info.plist, not as a capability. Push is not used.
3. Create the app record in App Store Connect with the same bundle id and the
   name shown on the store.
4. Create an **Apple Distribution** certificate, export it from Keychain as a
   `.p12` with a password, and create an **App Store** provisioning profile for
   that bundle id and certificate. Download the `.mobileprovision`.
5. Create an **App Store Connect API key** (Users and Access → Integrations),
   role App Manager. Download the `.p8` once; note the Key ID and Issuer ID.
6. Put the Team ID into `ios/ExportOptions.plist` (replace
   `REPLACE_WITH_TEAM_ID`). If the runner image ships Xcode 26, change `method`
   from `app-store` to `app-store-connect`.
7. Repository secrets:

   | Secret | Value |
   | --- | --- |
   | `IOS_TEAM_ID` | the 10-character Team ID |
   | `IOS_CERTIFICATE_P12_BASE64` | `base64 -i dist.p12 \| pbcopy` |
   | `IOS_CERTIFICATE_PASSWORD` | the export password |
   | `IOS_PROVISIONING_PROFILE_BASE64` | `base64 -i profile.mobileprovision \| pbcopy` |
   | `IOS_KEYCHAIN_PASSWORD` | any random string, used only inside the run |
   | `APP_STORE_CONNECT_KEY_ID` | Key ID |
   | `APP_STORE_CONNECT_ISSUER_ID` | Issuer ID |
   | `APP_STORE_CONNECT_KEY` | the whole `.p8` file contents |

8. Run the workflow. It builds the IPA with `--build-number` set to the run
   number (so TestFlight accepts repeated uploads) and uploads it with
   `xcrun altool`. If a future Xcode drops `altool`, upload the IPA with
   Transporter or `xcrun iTMSTransporter` instead.
9. In App Store Connect → TestFlight, add yourself as an internal tester. The
   first build waits for Apple's processing, usually 10 to 30 minutes.
10. Export compliance: the app uses standard HTTPS and its own encrypted
    peer-to-peer link. Answer the export questions once, in App Store Connect.

## What is not verified

- The workflow has never run. The macOS image, the CocoaPods versions pulled by
  `flutter_webrtc`, and the Xcode version are the likely first failures.
- No build of this app has ever been installed on a phone. Nothing here claims
  the app runs on Android or iOS.
- The Android signing patch above is written but not compiled.
- Real eTrack GPS, background tracking and two-phone sync are still unproven.
