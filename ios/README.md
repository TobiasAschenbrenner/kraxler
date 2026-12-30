# iOS application

The Kraxler iPhone application is built with Swift and SwiftUI.

## Map card design guide

Use the shared components under `Kraxler/Kraxler/Features/App` when adding a card.

- `KraxlerCard` provides the glass and clips at the card edge. Keep the Settings form flush with the rounded edge. Use the stable `mapCardBottomInset` for its scroll content margin so the last row stays reachable without cutting off the list during a drag.
- Use `cardPageBackground()` inside each map card navigation page. Full-height pages cover the shadow behind the stack so returning by tap or swipe finishes smoothly in light mode. Leave floating pages transparent so they share the card’s glass.
- Use `cardHeadingFont(.expanded)` for 30-point bold titles and `cardHeadingFont(.compact)` for 18-point semibold navigation titles. Both scale with Dynamic Type. In a two-line header only the subtitle uses a smaller style. On a route, the area name uses the full title style until the route name takes its place. Settings and Library use the same scrolling title. The large label moves up with the list. Use the same state and animation for the compact title, glass and divider in both directions. Keep the glass hidden during the first few points of title movement. Keep the compact title centered when the Library picker comes back. Let short lists fit without extra scroll space.
- Supply Back and Close through `CardHeader`. Use the primary label color for both icons and keep blue for actions and active states. Show the root control in the first frame and keep it in place while switching map cards. Once a page supplies its buttons, it owns both actions and accessibility labels, including any intentionally empty slots. `KraxlerCard` draws a single pair above the stack so shared controls stay still while pages slide. Use the system interactive swipe from the edge and the card body. Clip the sliding page to the visible card height. Round all four corners when floating and both top corners at full height. Remove the temporary clip when the transition finishes or is cancelled. Leave horizontal scroll views and input controls alone. Keep only shared buttons during a paused swipe and bring in new buttons as the destination settles. Reserve local Back actions for steps within a screen and dismissing a root filter.
- Areas opened directly from the map use the same two-line layout at both card heights. Put the expanded name, metadata and filter chips in the first section of the route list so a drag can start anywhere on the summary. Scroll any extra height of a wrapped title away before applying the same compact title threshold as Settings. Preserve the row height and hide its duplicate labels from VoiceOver while the compact summary is visible. Keep the route count, grades and discipline together with a 24-point gap before the list. An extra Routes heading would repeat the count.
- In an area opened from Downloads, keep the name and metadata centered between Back and Close at both card heights. Only the glass and divider fade in as the route list scrolls. Leave applied filter chips in the list.
- Use `AccountPortrait` to align the center of the 84-point editor photo with the 100-point account photo.
- In a route, let the large name scroll under the buttons without a hard edge. Fade each line before it crosses the area label, then switch to the compact header as the last line reaches it. Keep its original height so the grade and controls never jump. Follow the same timing as Settings. Fade the logo and area name out before showing the route with the area beneath it. Keep a single visible heading even when scrolling reverses.
- Swipe through the topo strip at either card height. Tap a photo to open it full screen. Swipe sideways to change photos or down to return to the same photo in the card. Pinch or double-tap to zoom. While zoomed in, drag to pan. The close button works at any zoom. Downloaded photos load from the phone.
- Search uses the shared group fill for Recents, Suggested Routes, result lists and loading placeholders. The search field, Back, Close and result actions slide with their pages while the card and grabber stay in place.
- `CardSectionStyle` derives rows, fields and controls from the same expansion progress in either direction. A floating card uses a light tint over the map in both appearances. Expanded cards use system grouped backgrounds with white sections on pale gray in light mode and charcoal sections on black in dark mode. Respect Reduce Transparency.
- Use `isMapCardExpanded` for behavior. Use `cardInputFocus` on a form or search page so tapping a field expands the card and collapsing dismisses the keyboard without clearing its draft.
- Publish floating actions through `CardActionPreference`. The outer card holds their screen position. Hide the departing route or filter action as soon as Back commits, whether by tap or swipe. Let area and route content stay visible to the bottom edge. Use scroll margins to keep the last row reachable. Reserve the bottom fade for the full-width filter action.
- Keep the native Saved / Ticked picker mounted when switching Library sections. Reset only the list below it. Move the title and picker together with `CardTitleLift` from the first point of scrolling. Hide the picker as the title centers and reveal it on a short reverse scroll or a return to the large title.
- Use `ClimbingChoiceButtonStyle` for the discipline tiles in onboarding and preferences and the climbing style chips in Filters. They share label weights, colors and press feedback. Keep grade editor layout changes separate from the button animation.
- Celebrate a new tick with the Postmark ticket. Tapping the backdrop has the same effect as Done and keeps the tick. Tapping the ticket leaves it open. Only Undo tick reverses the action. Use the same bundled rock illustrations as Search even if the route has a topo. Fade the backdrop and controls in place over 180 ms while the ticket grows from 96% to full size at its final angle. Keep the stamp and success haptic together at 330 ms, respect Reduce Motion and stack the 46-point actions at accessibility text sizes.
- Filters, Change email and the Postmark Done button share the Soft glass finish in `CardPrimaryActionStyle`. Use a light blue tint, navy text and soft reflections at opposite ends of the capsule. Keep the native glass interaction, 46-point minimum height and Dynamic Type support. Use an opaque fill for disabled actions and Reduce Transparency. Avoid an extra border or footer.

Check slow drags in both directions, release halfway, and try Back from a route or Filters in both card heights. Test Filters from both the map and an area. Keep counting off the main thread and read the expansion tint only in the backgrounds of expensive controls. Test both appearances and keep the keyboard open when checking collapse.

### Search

The online map prepares the area list in memory for five minutes. Search shares that request and shows areas and Recents while route suggestions load. A connection change invalidates the cache.

With fewer than two characters in the field, show up to six illustrated areas in a freely scrolling strip. Page Recents three at a time, up to nine. Keep up to five suggested routes in a vertical list. Both horizontal gestures work at half height. Use the same rock artwork in the strip and area list. The pictures illustrate climbing styles and do not identify the geology of a particular site.

Let content scroll behind the Search field and Close button. Use the shared translucent header for detail lists. Show the same six areas in the online list as in the strip. Keep the full list of downloads accessible offline. Check the last page of eight Recents during a slow drag in both directions. Its horizontal position should stay fixed.

Alternate matching disciplines in Suggested routes and rotate through crags within each discipline. Respect grades and skip ticks. For two disciplines with enough matches, the nearer one gets three spots and the other gets two. Online, start with route summaries around the first 12 crags. If the suggestions lack enough matches for the selected disciplines, widen once to cover all known crags. Offline, use only downloads.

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

New email accounts enter setup after verification. Apple and Google use Firebase's new-user result. The app remembers unfinished setup per account on this device. Existing users can open Settings directly without doing setup again.

Continue opens climbing preferences immediately and saves a changed name or photo in parallel. Finishing the second step waits for any remaining upload. A failed save keeps the draft and grade selections available for retry. Skip on the first step keeps the provider details or the default avatar and “Climber” name. Skip on the second keeps the profile and discards the style selections. Both skips leave grades unrestricted. Get started saves the selected disciplines with Any for unset bounds. Preferred hand stays in Settings.

The app caches choices by account. Pending preferences and the setup result sync when the profile API advertises support, on launch or reconnect. Older servers still handle names and photos. The map opens without waiting for preference sync.

## Offline areas and map movement

Opening a route or area from Search keeps the current card height, as does opening an area from Downloads. Back returns to the previous list and preserves the search query and scroll position. Close returns to the map. The map recenters behind the card. Lower a full-height card to see the destination. Check nearby and distant selections at both heights and with Reduce Motion on.

New and refreshed downloads cover a 5 km radius through zoom 14. This keeps the map at the detail level used by Recenter and skips extra building detail at zooms 15 and 16. Route pins, route records and topo images are separate. Existing downloads stay in place until the user updates or removes them.

The optional simulator test needs network access and a working Mapbox configuration. It downloads Springtime and retries Peilstein, then checks the stored routes and a local topo with network access disabled in the repository. Run from `ios` with the following command.

```sh
TEST_RUNNER_KRAXLER_LIVE_DOWNLOADS=1 xcodebuild test \
  -project Kraxler/Kraxler.xcodeproj -scheme Kraxler \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -only-testing:KraxlerTests
```

## Offline profile

After a successful save or online profile load, Settings can show the last confirmed name and picture on an offline launch. The name works without a photo and survives a photo download failure or removal. The map and Settings share a 256 × 256 thumbnail of up to 48 KiB. A renewed Cloudinary link for the same photo reuses the saved copy.

The phone keeps the name, thumbnail and fingerprints of the owner and photo in Application Support with complete file protection in a folder excluded from backups. The signed link and email address are omitted. Sign-out, deletion and account changes clear this record. After a normal sign-out a single thumbnail stays in memory for up to two minutes for a quick return to the same verified account. The next sign-in consumes it, including a different or unverified account, which sees no preview. The server must confirm the same photo before it is saved offline again. Deletion skips this preview. Editing the photo and name requires a connection.

Climbing preferences remain editable offline. Disciplines, grade systems and bounds are saved per account. On launch, a pending edit takes precedence over the last synced settings. The app retries on reconnect and keeps changes queued until the server confirms them. Confirmed account deletion clears both saved and pending preferences. Downloaded areas and topos have separate storage.

## Account deletion

When the connected backend advertises account deletion, open **Settings → Account → Delete account**. The confirmation card shows the offline area count when downloads are available. They stay by default. Selecting the checkbox removes local copies for everyone on that iPhone. The second **Delete account** tap uses the current session without a password field. Email and Google sessions work regardless of sign-in age. Expired or revoked sessions require sign-in again. Apple needs a new authorization code for revocation. Until deletion starts, tapping outside the dialog works like **Cancel** and clears the checkbox. An active request cannot be cancelled by tapping outside the card.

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

- Load Settings online. Quit the app, enable Airplane Mode with Wi-Fi off, and relaunch. Open the account row and check the cached name and photo. Confirm Edit account, Change email and Delete account are hidden while offline. Save a climbing style and grade range offline. Relaunch offline and check the saved choices. Reconnect and verify that Edit account returns and the changes sync.
- Change the name, remove the photo and repeat the offline check. Sign out and verify another account never shows the first account’s name, picture or climbing preferences.
- Use disposable accounts only. Cancel deletion and check that the account still works. Try an email or Google session older than five minutes. Confirm deletion once with downloads kept, verify immediate sign-out and register with the same email. Verify again, check that setup starts fresh and confirm the old saved routes, ticks and profile are absent. Repeat with download removal on a test device.
- Check Apple reauthentication and cancellation on a signed device. Delete a Google-linked Kraxler account after a cold launch, then check Kraxler is absent from Google connections. Simulated provider screens do not verify live provider configuration.

- Register with email and password. Confirm the map stays closed, including after relaunch. Check that resend unlocks after 30 seconds. Open the link on a second device and return to Kraxler. Your profile should open automatically.
- Skip setup and check for the default profile and unrestricted grades. Relaunch the app and confirm the map opens directly.
- With another new account, set a photo and name. Choose several disciplines and a grade range. Use Back, then Continue. Confirm that choices survive the round trip, finish setup and update the name and picture in **Settings → Account → Edit account**. Relaunch and verify the saved choices.
- Open Settings → Account. Open **Edit account**, save a change and open **Change email** from Account. Enter a new address and send the link. A recent sign-in should work immediately. After the five-minute window, verify the password prompt preserves the new address and blocks resubmission until a password is entered. The original email should work until the link is opened. Check the update message and new address on the account screen, or sign back in with the suggested address if Firebase ended the session. A voluntary sign-out should never prefill the next sign-in.
- Check that saved routes and ticks still belong to the same account. Relaunch offline with a verified account and open a downloaded area.
- Register with an existing address. Check the inline warning and Sign in link. Only the email should carry over. Enter a wrong password and check that editing clears the warning.
- Choose Forgot password, send the reset link, and check the countdown. Set a new password in the browser, then sign in again. Check expired, previously used and mismatched links in the local test environment.
- Check Apple and Google sign-in separately. New accounts should see setup with available provider details. Returning accounts should reach the map directly. Account should display the email address and hide Change email for both providers.
- Check invalid, expired and reused links once [branded delivery](../backend/README.md#enable-branded-email-on-the-existing-server) is enabled. Until then, the current server uses Firebase's standard messages. No Resend key belongs in the iPhone app.
