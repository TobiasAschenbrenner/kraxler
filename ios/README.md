# iOS application

The Kraxler iPhone application is built with Swift and SwiftUI.

## Requirements

- Xcode 27 or later
- iOS 26.0 or later

## Open the project

Open `Kraxler/Kraxler.xcodeproj` in Xcode. The project includes:

- `Kraxler` — application target
- `KraxlerTests` — Swift Testing unit-test target
- `KraxlerUITests` — XCTest UI-test target

The bundle identifier is `com.tobiasaschenbrenner.kraxler`. Automatic signing
is enabled, but a development team is not required when running in the iOS
Simulator. A personal or paid Apple developer team can be selected when the app
is installed on a physical iPhone. Sign in with Apple additionally requires the
corresponding capability and an active Apple Developer Program membership.

The initial target is iPhone only. Location access is configured for showing the
user's position and nearby climbing areas on the map.

## Account verification

With the [Auth emulator running](../backend/README.md#test-locally), use the following command from this directory with an installed simulator name. The opt-in test uses an isolated Firebase app. The UI tests use local fixtures.

```sh
TEST_RUNNER_KRAXLER_AUTH_EMULATOR=1 xcodebuild test \
  -project Kraxler/Kraxler.xcodeproj -scheme Kraxler \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -only-testing:KraxlerTests -only-testing:KraxlerUITests/EmailVerificationUITests
```

### Device checks before merging

- Register with email and password. Confirm the map stays closed, including after relaunch. Check that resend unlocks after 30 seconds. Open the link on a second device and return to Kraxler. The map should open automatically.
- Open Profile → Edit Profile, start a name edit and tap the email row. Enter a new address and confirm the current password. Verify the form stays disabled until both are present. The original email should work until the link is opened. Check the update message and preserved name draft, or sign back in with the suggested address if Firebase ended the session. A voluntary sign-out should never prefill the next sign-in.
- Check that saved routes and ticks still belong to the same account. Relaunch offline with a verified account and open a downloaded area.
- Register with an existing address. Check the inline warning and Sign in link. Only the email should carry over. Enter a wrong password and check that editing clears the warning.
- Choose Forgot password, send the reset link, and check the countdown. Set a new password in the browser, then sign in again. Check expired, previously used and mismatched links in the local test environment.
- Check Apple and Google sign-in separately. Each should open the map without a verification prompt and display a provider-managed address.
- Check invalid, expired and reused links once [branded delivery](../backend/README.md#enable-branded-email-on-the-existing-server) is enabled. Until then, the current server uses Firebase's standard messages. No Resend key belongs in the iPhone app.
