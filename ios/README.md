[← Kraxler](../README.md)

# iOS development

Open `ios/Kraxler/Kraxler.xcodeproj` in Xcode 27+ and select **Kraxler**. The app targets iPhone on iOS 26+.

- `Features` groups SwiftUI screens and state by user task.
- `Domain` defines area, route and grade rules.
- `Core` handles networking and local storage.
- `KraxlerTests` uses Swift Testing. `KraxlerUITests` drives the app with XCTest.

## Configure a development build

- **Mapbox.** In `ios/Kraxler/Config/MapboxSecrets.xcconfig`, set `MAPBOX_ACCESS_TOKEN = your_public_mapbox_token`. Git ignores this file.
- **API.** The default is the hosted service. For local simulator work, set `APIClient.defaultBaseURL` to `http://localhost:3000`. On an iPhone, use an HTTPS address reachable from the device.
- **Signing.** A simulator needs no development team. For a device, select your team in **Signing & Capabilities**. Sign in with Apple also requires the capability and an active developer membership.

<details>
<summary>Connect a separate Firebase project</summary>

Register the app’s bundle identifier in Firebase. Replace `GoogleService-Info.plist`, update the reversed Google client ID in the URL schemes and enable the required providers. Use the same Firebase project in the API.

Configure Apple’s Services ID and OAuth code flow in Firebase for revocation. Keep provider signing keys and Firebase Admin credentials on the server.

</details>

## Map and navigation

- **Cards.** Use `KraxlerCard` for layout and `CardHeader` for Back and Close. The compact header accepts drag gestures and blocks taps on hidden rows. Its tint follows the card as it moves.
- **Search.** Opening an area or route preserves the card height. Back restores the query and scroll position. Close returns to the map.
- **Filters.** Map and area cards share one selection. Changes apply immediately and survive dismissal. **Clear** resets the selection. A visible cluster at the screen edge counts all its members.
- **Topos.** The strip and viewer share the selected photo. The gallery loads it first, then preloads adjacent images. At normal scale, swipe sideways to change photos or down to dismiss. When zoomed, drag to pan.

## Search and suggestions

The app caches the area index for five minutes. With location access, it sorts nearby areas by straight-line distance. Otherwise it sorts by name.

Suggestions start with up to 12 climbing areas and widen once if preferred disciplines lack matches. The app alternates disciplines and crags, excludes ticked routes and shows up to five suggestions. Grade comparisons stay within a discipline family.

## Account state offline

| Scope | Behaviour |
| --- | --- |
| Device | Complete area downloads remain available across sign-ins. |
| Account | Saved routes, ticks and climbing preferences persist locally. Pending edits take priority until the API confirms them. |
| Profile | The last confirmed name and thumbnail are available offline. Signing out clears the protected file. |

Deleting an account keeps shared downloads by default. Choosing to remove them affects everyone using that phone. An interrupted deletion requires fresh confirmation before another attempt.
