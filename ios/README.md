# iOS application

The Kraxler iPhone application is built with Swift and SwiftUI.

## Map card design guide

Use the shared components under `Kraxler/Kraxler/Features/App` when adding a card.

- `KraxlerCard` provides the glass and clips at the card edge. Keep the Profile form flush with the rounded edge. Reserve the home indicator in its scroll content margin so the last row stays reachable without cutting off the list during a drag.
- `CardSectionStyle` derives rows, fields and controls from the same expansion progress in either direction. A floating card uses a light tint over the map in both appearances. A fully expanded card uses system surfaces. Respect Reduce Transparency.
- Use `isMapCardExpanded` for behavior. Use `cardInputFocus` on a form or search page so tapping a field expands the card and collapsing dismisses the keyboard without clearing its draft.
- Publish floating actions through `CardActionPreference`. The outer card holds their screen position. Hide the departing route or filter action as soon as Back commits, whether by tap or edge swipe.
- Keep the native Saved / Ticked picker mounted when switching Library sections. Reset only the list below it.
- Use `ClimbingChoiceButtonStyle` for the discipline tiles in onboarding and preferences and the climbing style chips in Filters. They share label weights, colors and press feedback. Keep grade editor layout changes separate from the button animation.
- Filters and Change email share the Soft glass finish in `CardPrimaryActionStyle`. Use a light blue tint, navy text and soft reflections at opposite ends of the capsule. Keep the native glass interaction, 46-point minimum height and Dynamic Type support. Use an opaque fill for disabled actions and Reduce Transparency. Avoid an extra border or footer.

Check slow drags in both directions, release halfway, and try Back from a route or Filters in both card heights. Test Filters from both the map and an area. Keep counting off the main thread and read the expansion tint only in the backgrounds of expensive controls. Test both appearances and keep the keyboard open when checking collapse.

### Search

With fewer than two characters in the field, show up to six illustrated areas in a freely scrolling strip. Page Recents three at a time, up to nine. Keep up to five suggested routes in a vertical list. Both horizontal gestures work at half height. Use the same rock artwork in the strip and area list. The pictures illustrate climbing styles and do not identify the geology of a particular site.

Let content scroll behind the Search field and Close button. Use the shared translucent header for detail lists. Show the same six areas in the online list as in the strip. Keep the full list of downloads accessible offline. Check the last page of eight Recents during a slow drag in both directions. Its horizontal position should stay fixed.

Alternate matching disciplines in Suggested routes and rotate through crags within each discipline. Respect grades and skip ticks. For two disciplines with enough matches, the nearer one gets three spots and the other gets two. Online, start with route summaries around the first 12 crags and widen once to the first 48 if needed. Offline, use only downloads.

Keep the most recent 30 distinct selections per account on the device. Opening an area pin counts as a visit. Filter for usable downloads before selecting the offline preview or clearing a group. Check that removing an item brings the next one forward and that Undo restores the original order.

Distances are straight-line estimates from a recent authorized location. Without a fix, sort areas alphabetically and hide distances. Grade ranges use approximate comparisons between Font and V-scale or French and UIAA. Always display the original grade. Choosing only a grade system in Filters limits results to that system.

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

Continue opens climbing preferences immediately and saves a changed name or photo in parallel. Finishing the second step waits for any remaining upload. A failed save keeps the draft and grade selections available for retry. Skip on the first step keeps the provider details or the default avatar and “Climber” name. Skip on the second keeps the profile and discards the style selections. Both skips leave grades unrestricted. Get started saves the selected disciplines with Any for unset bounds. Preferred hand stays in Profile.

The app caches choices by account. Pending preferences and the setup result sync when the profile API advertises support, on launch or reconnect. Older servers still handle names and photos. The map opens without waiting for preference sync.

## Offline profile

After a successful save or online profile load, Profile can show the last confirmed name and picture on an offline launch. The name works without a photo and survives a photo download failure or removal. The map and Profile share a 256 × 256 thumbnail of up to 48 KiB. A renewed Cloudinary link for the same photo reuses the saved copy.

The phone keeps the name, thumbnail and fingerprints of the owner and photo in Application Support with complete file protection in a folder excluded from backups. The signed link and email address are omitted. Sign-out, deletion and account changes clear this record. The next sign-in needs an online profile load to repopulate it. The edit pencil is hidden offline.

Climbing preferences remain editable offline. Disciplines, grade systems and bounds are saved per account. On launch, a pending edit takes precedence over the last synced settings. The app retries on reconnect and keeps changes queued until the server confirms them. Confirmed account deletion clears both saved and pending preferences. Downloaded areas and topos have separate storage.

## Account deletion

When the connected backend advertises account deletion, open **Profile → Edit Profile → Delete account**. The confirmation card shows the offline area count when downloads are available. They stay by default. Selecting the checkbox removes local copies for everyone on that iPhone. The second **Delete account** tap uses the current session without a password field. Email and Google sessions work regardless of sign-in age. Expired or revoked sessions require sign-in again. Apple needs a new authorization code for revocation. Until deletion starts, tapping outside the dialog works like **Cancel** and clears the checkbox. An active request cannot be cancelled by tapping outside the card.

After confirmation and any Apple authorization, Kraxler returns to the welcome screen and pauses private sync. The original session remains available to the deletion requests only. A second sign-in waits until they finish. For temporary network and server errors, only the interrupted request retries, after 650 ms and 1.5 s. Authorization prompts, one-use codes, local cleanup and permanent errors never trigger another automatic attempt. Cancelling Apple authorization leaves the account signed in.

The app requests background time when switching apps. After a successful deletion the welcome screen shows “Your account has been deleted.” for four seconds. After a failure it signs out and shows “Couldn’t confirm deletion. Please try again.” If the app is interrupted, restoring the affected session signs it out once. Signing in again never resumes deletion. A new attempt requires fresh confirmation and a new download choice. An unconfirmed result can mean a response was lost. The updated app requires the [protected server endpoints](../backend/README.md#account-deletion). On older deployments the app stops safely before changing data. If the identity still exists, sign back in to access the original profile, photo, saved routes and ticks. Only confirmed deletion clears the local library, preferences and any selected downloads. A local cleanup error has a separate message.

For email and Google, the server deletes the Firebase identity before erasing private data. The app attempts [Google disconnect](https://developers.google.com/identity/sign-in/ios/disconnect) only for the matching Google user, restoring the Google session silently if needed. Ordinary sign-out keeps the grant. For Apple the app requests revocation once and deletes the Firebase identity on the device. Configure the Services ID and OAuth code flow in [Firebase](https://firebase.google.com/docs/auth/ios/apple#token_revocation) for automatic disconnection. If a provider cannot disconnect after confirmation, Kraxler offers [Apple instructions](https://support.apple.com/en-us/102571) or [Google connections](https://myaccount.google.com/connections) separately from the deletion result. Never put the Apple signing key in the app or the repository.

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

- Load Profile online. Quit the app, enable Airplane Mode with Wi-Fi off, and relaunch. Check the name, the photo and the absence of the pencil. Save a climbing style and grade range offline. Relaunch offline and check the saved choices. Reconnect and verify that the pencil returns and the changes sync.
- Change the name, remove the photo and repeat the offline check. Sign out and verify another account never shows the first account’s name, picture or climbing preferences.
- Use disposable accounts only. Cancel deletion and check that the account still works. Try an email or Google session older than five minutes. Confirm deletion once with downloads kept, verify immediate sign-out and register with the same email. Verify again, check that setup starts fresh and confirm the old saved routes, ticks and profile are absent. Repeat with download removal on a test device.
- Check Apple reauthentication and cancellation on a signed device. Delete a Google-linked Kraxler account after a cold launch, then check Kraxler is absent from Google connections. Simulated provider screens do not verify live provider configuration.

- Register with email and password. Confirm the map stays closed, including after relaunch. Check that resend unlocks after 30 seconds. Open the link on a second device and return to Kraxler. Your profile should open automatically.
- Skip setup and check for the default profile and unrestricted grades. Relaunch the app and confirm the map opens directly.
- With another new account, set a photo and name. Choose several disciplines and a grade range. Use Back, then Continue. Confirm that choices survive the round trip, finish setup and edit the details in Profile. Relaunch and verify the saved choices.
- Open Profile → Edit Profile, start a name edit and tap the email row. Enter a new address and send the link. A recent sign-in should work immediately. After the five-minute window, verify the password prompt preserves the new address and blocks resubmission until a password is entered. The original email should work until the link is opened. Check the update message and preserved name draft, or sign back in with the suggested address if Firebase ended the session. A voluntary sign-out should never prefill the next sign-in.
- Check that saved routes and ticks still belong to the same account. Relaunch offline with a verified account and open a downloaded area.
- Register with an existing address. Check the inline warning and Sign in link. Only the email should carry over. Enter a wrong password and check that editing clears the warning.
- Choose Forgot password, send the reset link, and check the countdown. Set a new password in the browser, then sign in again. Check expired, previously used and mismatched links in the local test environment.
- Check Apple and Google sign-in separately. New accounts should see setup with available provider details. Returning accounts should reach the map directly. Edit Profile should show just the read-only email address for both providers.
- Check invalid, expired and reused links once [branded delivery](../backend/README.md#enable-branded-email-on-the-existing-server) is enabled. Until then, the current server uses Firebase's standard messages. No Resend key belongs in the iPhone app.
