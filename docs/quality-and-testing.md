[← Kraxler](../README.md)

# Clean code and automated testing

## Where changes belong

| Change | Responsibility | Regression check |
| --- | --- | --- |
| Grades | Domain rules compare equivalent grades within a discipline family. | The API and Swift tests use the same fixture. Online and offline matches agree. |
| Map | `MapMarkerStore` loads data. `MarkerLayout` groups visible pins. | Clearing a filter after zooming in leaves distant routes off the map. |
| Offline access | `ClimbingRepository` selects the source. `DiscoveryCache` handles expiry. | A downloaded guide opens after an offline restart. |
| Library | `LibrarySyncQueue` keeps the latest edit per route. | A delayed response cannot overwrite a newer edit or cross accounts. |

`createApp` accepts identity and photo services, so tests can simulate provider failures against real Express handlers and a temporary MongoDB instance. On iOS, fixtures supply connectivity and data to the app’s SwiftUI screens.

## Continuous integration

![GitHub Actions runs the API checks first and the selected iOS checks second. A separate workflow audits dependencies weekly.](images/ci.svg)

GitHub Actions checks the API on pull requests and pushes to `main`. Changes to iOS or the CI workflow trigger the simulator job after the API passes. Manual runs include both jobs. The Monday dependency audit fails on high or critical npm advisories.

## Local verification

Build 3 was checked with Node.js 24, MongoDB 8.2.6 and an iPhone 17 Pro simulator on iOS 26.5.

| Suite | Passed | Failed | Skipped |
| --- | ---: | ---: | ---: |
| API · Vitest and Supertest | 142 | 0 | 3 |
| iOS · Swift Testing | 212 | 0 | 2 |
| iOS · selected XCTest UI tests | 10 | 0 | 0 |

The ten UI checks span two runs covering map gestures, live filters, Search and the topo viewer. Four skipped checks require the Firebase Auth emulator. The fifth downloads live tiles and photos.

## Run the checks

After installing dependencies, run the API checks from `backend/`. The first test run downloads the MongoDB binary.

```sh
npm run lint && npm run typecheck && npm run build
npm test -- --no-cache
```

In Xcode, choose **Kraxler** and an iPhone simulator. Use **Product → Test** for the full scheme. The CI subset uses an empty map style when a Mapbox token is unavailable.

<details>
<summary>Run the Swift tests and five CI interface checks</summary>

From `ios/Kraxler/`, substitute an installed simulator name if needed.

```sh
xcodebuild test -project Kraxler.xcodeproj -scheme Kraxler \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -onlyUsePackageVersionsFromResolvedFile -parallel-testing-enabled NO \
  -only-testing:KraxlerTests \
  -only-testing:KraxlerUITests/OfflineLibraryTests \
  -only-testing:KraxlerUITests/OfflineIndicatorTests \
  -only-testing:KraxlerUITests/SearchDiscoveryUITests/testOfflineRecentsAndSuggestedRoute \
  -only-testing:KraxlerUITests/MapMarkerTests/testShowOnMapCentersTheRouteAboveTheCard \
  -only-testing:KraxlerUITests/DownloadStateTests/testPauseResumeAndSwipeCancellation
```

The five flows cover reconnection, offline images, offline search, route centring and download controls. To check labels, traits and tap targets at large text sizes, replace the selectors with `-only-testing:KraxlerUITests/AccessibilityTests`.

</details>

<details>
<summary>Include the optional identity and live download tests</summary>

From `backend/`, start the Auth emulator in a separate terminal.

```sh
npx firebase-tools@16.0.1 emulators:start --only auth \
  --project demo-kraxler-phase15 --config firebase.test.json
```

- **API.** Run `KRAXLER_AUTH_EMULATOR=1 npm test` from `backend/`.
- **iOS sign-in.** Prefix the Xcode command above with `TEST_RUNNER_KRAXLER_AUTH_EMULATOR=1`.
- **Live download.** With network access and a Mapbox token, prefix it with `TEST_RUNNER_KRAXLER_LIVE_DOWNLOADS=1`. This check uses Springtime and Peilstein in the hosted catalogue.

</details>

<details>
<summary>Verify offline sync and accessibility on an iPhone</summary>

1. Sign in, save a route with a topo and download its area. Confirm it appears in **Settings → Downloads**.
2. Enable Airplane Mode, switch Wi-Fi off and relaunch. Find the area, open the topo and tick the route.
3. Reconnect and wait for sync. Sign out and back in. Verify one saved route and one tick for that climb.
4. Repeat Search → Route → Back with VoiceOver, larger text and Reduce Motion. Check that focus returns to the selected result.

</details>
