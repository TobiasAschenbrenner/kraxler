[Kraxler](../README.md) / Code quality and tests

# Clean code and automated testing

## Verification snapshot

Local verification through `afce0ed` used Node 24.12.0, MongoDB 8.2.6, the Firebase Auth emulator and an iPhone 17 Pro simulator on iOS 26.5.

| Check | Passed | Failed | Skipped |
|---|---:|---:|---:|
| Backend · Vitest and Supertest | 145 | 0 | 0 |
| iOS · Swift Testing | 201 | 0 | 1 |
| iOS · XCTest interface tests | 109 | 0 | 0 |

These local results combine multiple runs, including targeted reruns after fixes. Each test counts once. The skipped [live download test](../ios/README.md#offline-areas-and-map-movement) needs a configured Mapbox token. On a fresh iOS 27.3 simulator, the five CI interface checks, the accessibility audit and both offline profile tests also passed.

A clean install passed lint, type checks, compilation and the default API tests. Running the seed twice left six area records and five routes. Both health checks returned HTTP 200 and searching for Cuvier returned two areas.

## Code structure

- [App test services](../ios/Kraxler/Kraxler/Features/App/UITestAppServices.swift) supply connectivity and fixture data to the real screens. [createApp](../backend/src/app.ts) accepts identity and photo services, so tests can reproduce failures locally.
- [DiscoveryCache](../ios/Kraxler/Kraxler/Core/Networking/DiscoveryCache.swift) owns the five-minute lifetime, map bounds and connectivity revision. [ClimbingRepository](../ios/Kraxler/Kraxler/Core/Networking/ClimbingRepository.swift) selects the online or downloaded catalogue.
- [Grade comparison](../ios/Kraxler/Kraxler/Domain/GradeComparison.swift) groups equivalent grades within a discipline family. Both the [API test](../backend/test/routes.integration.test.ts) and [Swift test](../ios/Kraxler/KraxlerTests/RouteContractTests.swift) read the [same response](../ios/Kraxler/KraxlerTests/Fixtures/area-routes.json). The Swift test filters it online and from SwiftData.
- Tests are grouped by behaviour. [Database setup](../backend/test/support/database.ts) starts and stops isolated MongoDB processes. [Card helpers](../ios/Kraxler/KraxlerUITests/MapCardTestSupport.swift) handle repeatable navigation.

## What the tests protect

| Failure to prevent | Repeatable check |
|---|---|
| A route disappears because it belongs to a sector or its crag is outside the viewport | [API route lookups](../backend/test/routes.integration.test.ts) · [Map placement](../ios/Kraxler/KraxlerTests/MapMarkerTests.swift) |
| A bad image or failed update destroys a working download | [Topo storage](../ios/Kraxler/KraxlerTests/OfflineTopoStoreTests.swift) · [Download state](../ios/Kraxler/KraxlerTests/OfflineDownloadsStoreTests.swift) |
| A climber reopens the app without reception and loses a guide | [Relaunch from disk with failed token refresh](../ios/Kraxler/KraxlerTests/OfflineRelaunchTests.swift) |
| A lost confirmation duplicates a tick or a late response reaches the next account | [Library sync](../ios/Kraxler/KraxlerTests/LibrarySyncTests.swift) · [Account switching](../ios/Kraxler/KraxlerTests/LibraryStateSafetyTests.swift) |
| A provider failure during deletion removes an active user's profile | [API failure and recovery](../backend/test/account-deletion.integration.test.ts) · [iPhone confirmation and sign-out](../ios/Kraxler/KraxlerTests/AccountDeletionTests.swift) |

## Continuous integration

![Pull request, main and manual checks with a separate scheduled dependency audit](images/ci.svg)

[CI](../.github/workflows/ci.yml) runs the simulator job after the API passes when iOS files or the CI workflow change. Manual runs include both jobs. The [weekly audit](../.github/workflows/dependencies.yml) checks the lockfile independently. Both workflows use read-only repository access.

## Repeat the checks

From `backend/` after [setup](../README.md#run-locally), run

```sh
npm run lint
npm run typecheck
npm run build
npm test -- --no-cache
```

The first run downloads MongoDB 8.2.6. For the three additional API identity checks, start the [Auth emulator](../backend/README.md#test-locally) and run `KRAXLER_AUTH_EMULATOR=1 npm test`. Prefix the Xcode command with `TEST_RUNNER_KRAXLER_AUTH_EMULATOR=1` for the iOS identity check.

From `ios/Kraxler/`, select an installed simulator. This command runs the unit target and five interface tests covering reconnection, offline images in both appearances, offline search, route centering and download controls.

```sh
xcodebuild test -project Kraxler.xcodeproj -scheme Kraxler \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
  -onlyUsePackageVersionsFromResolvedFile -parallel-testing-enabled NO \
  -only-testing:KraxlerTests \
  -only-testing:KraxlerUITests/OfflineLibraryTests \
  -only-testing:KraxlerUITests/OfflineIndicatorTests \
  -only-testing:KraxlerUITests/SearchDiscoveryUITests/testOfflineRecentsAndSuggestedRoute \
  -only-testing:KraxlerUITests/MapMarkerTests/testShowOnMapCentersTheRouteAboveTheCard \
  -only-testing:KraxlerUITests/DownloadStateTests/testPauseResumeAndSwipeCancellation
```

The [interface tests](../ios/Kraxler/KraxlerUITests/) control data and connectivity. Without a token, [the test map](../ios/Kraxler/Kraxler/Features/Map/MapCanvas.swift) loads an empty local style. Mapbox still handles camera motion and marker placement. [Offline scenarios](../ios/Kraxler/Kraxler/Core/Networking/UITestOfflineScenario.swift) reconnect when the test returns the app to the foreground. The [live check](../ios/README.md#offline-areas-and-map-movement) exercises tile and media downloads. See [performance tests](performance/README.md) for request volume and timing.

For the full local interface suite, replace the `-only-testing` lines with `-only-testing:KraxlerUITests`. To isolate the [large-text audit](../ios/Kraxler/KraxlerUITests/AccessibilityTests.swift), use `-only-testing:KraxlerUITests/AccessibilityTests`. It checks labels and traits on the map and Settings, plus 44-point tap targets on the main map controls.

## Physical iPhone check

Use an area with a topo and a test account. The following steps check the complete guide on device.

| Step | Expected result |
|---|---|
| Sign in online, filter a crag, open a route and save it. | The route appears in **Library → Saved**. |
| Download the crag and wait for completion. | The area appears in **Settings → Downloaded areas**. |
| Enable airplane mode, switch Wi-Fi off, close the app and reopen it. | The signed-in climber can find the downloaded crag, zoom the map near it and open its routes and topo. |
| Tick the route while offline and reopen the library. | The tick persists in **Ticked**. |
| Restore connectivity and allow sync to finish. Sign out and back in. | The same account shows the saved route and a single tick. |

With VoiceOver, follow focus from Search to a route and back. Repeat with larger text and Reduce Motion. Check that the selected climb is announced and primary actions remain reachable.
