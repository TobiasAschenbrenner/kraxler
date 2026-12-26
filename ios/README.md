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

## First sign-in

New email accounts enter setup after verification. Apple and Google use Firebase's new-user result. The app remembers unfinished setup per account on this device. Existing users can open Profile directly without doing setup again.

Continue saves a changed name or photo through the existing profile API. Skip on the first step keeps the provider details or the default avatar and “Climber” name. Skip on the second keeps the profile and discards the style selections. Both skips leave grades unrestricted. Get started saves the selected disciplines with Any for unset bounds. Preferred hand stays in Profile.

The app caches choices by account. Pending preferences and the setup result sync when the profile API advertises support, on launch or reconnect. Older servers still handle names and photos. The map opens without waiting for preference sync.

## Account deletion

When the connected backend advertises account deletion, open **Profile → Edit Profile → Delete account**. The user confirms with their current password, Apple or Google. Downloaded climbing areas are shared on the device and stay by default. The separate switch removes local copies for everyone on that iPhone.

After confirmation the app pauses personal sync, requests server erasure, clears the account's local library and pending edits, and handles optional download cleanup. It revokes Apple authorization for Apple accounts and deletes the current Firebase user last. If interrupted, the same user can retry after signing in. The app remembers the pending choice locally and always asks for confirmation again.

## Account verification

With the [Auth emulator running](../backend/README.md#test-locally), use the following command from this directory with an installed simulator name. The opt-in test uses an isolated Firebase app. The UI tests use local fixtures.

```sh
TEST_RUNNER_KRAXLER_AUTH_EMULATOR=1 xcodebuild test \
  -project Kraxler/Kraxler.xcodeproj -scheme Kraxler \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -only-testing:KraxlerTests -only-testing:KraxlerUITests/EmailVerificationUITests \
  -only-testing:KraxlerUITests/AccountDeletionUITests \
  -only-testing:KraxlerUITests/OnboardingUITests
```

### Device checks before merging

- Use disposable accounts only. Cancel deletion and try an incorrect password. Check that the account still works. Delete with downloads kept, then register with the same email. Verify again, check that setup starts fresh and confirm the old saved routes, ticks and profile are absent. Repeat with download removal on a test device.
- Check Apple and Google reauthentication, including cancellation, on a signed device. Simulated provider screens do not verify live provider configuration.

- Register with email and password. Confirm the map stays closed, including after relaunch. Check that resend unlocks after 30 seconds. Open the link on a second device and return to Kraxler. Your profile should open automatically.
- Skip setup and check for the default profile and unrestricted grades. Relaunch the app and confirm the map opens directly.
- With another new account, set a photo and name. Choose several disciplines and a grade range. Use Back, then Continue. Confirm that choices survive the round trip, finish setup and edit the details in Profile. Relaunch and verify the saved choices.
- Open Profile → Edit Profile, start a name edit and tap the email row. Enter a new address and confirm the current password. Verify the form stays disabled until both are present. The original email should work until the link is opened. Check the update message and preserved name draft, or sign back in with the suggested address if Firebase ended the session. A voluntary sign-out should never prefill the next sign-in.
- Check that saved routes and ticks still belong to the same account. Relaunch offline with a verified account and open a downloaded area.
- Register with an existing address. Check the inline warning and Sign in link. Only the email should carry over. Enter a wrong password and check that editing clears the warning.
- Choose Forgot password, send the reset link, and check the countdown. Set a new password in the browser, then sign in again. Check expired, previously used and mismatched links in the local test environment.
- Check Apple and Google sign-in separately. New accounts should see setup with available provider details. Returning accounts should reach the map directly. Both should display a provider-managed address in Profile.
- Check invalid, expired and reused links once [branded delivery](../backend/README.md#enable-branded-email-on-the-existing-server) is enabled. Until then, the current server uses Firebase's standard messages. No Resend key belongs in the iPhone app.
