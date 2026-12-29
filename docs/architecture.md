[Kraxler](../README.md) / Architecture and deployment

# From a map pin to an offline guide

A climber can lose reception between choosing a crag and reaching the wall. Kraxler downloads a guide for that crag while online and records library changes locally until the phone can reach the API again.

![The iPhone, Express API, MongoDB Atlas, Firebase, Mapbox and Cloudinary](images/architecture.svg)

## Data sources

| Question | Component | Behavior |
|---|---|---|
| Which routes belong to the visible crags? | [Express map query](../backend/src/modules/routes/map-routes.ts) | The server resolves sectors and coordinates in one response. |
| Which pins and dots should be visible? | [Map marker store](../ios/Kraxler/Kraxler/Features/Map/MapMarkerStore.swift) | The phone can update the view as the camera moves within an already loaded window. |
| Where does a screen read a route? | [Climbing repository](../ios/Kraxler/Kraxler/Core/Networking/ClimbingRepository.swift) | The same detail screen can display a server response or a saved route with local images. |
| Who owns a save or tick? | [Authentication middleware](../backend/src/middleware/require-authentication.ts) | The API takes the user ID from a verified Firebase token. Shared route data stays separate. |

The API returns image references with the records. The phone downloads the bytes from Cloudinary. Topos belong to the shared guide. A [profile thumbnail](security.md#what-happens-to-a-profile-photo) belongs to one account.

## What survives a loss of reception?

![Online download, offline tick and replay after reconnection](images/offline-guide.svg)

The [queue](../ios/Kraxler/Kraxler/Features/Offline/OfflineDownloadsStore.swift) runs one transfer at a time. [Mapbox](../ios/Kraxler/Kraxler/Features/Offline/MapboxOfflineMapStore.swift) handles a 5 km radius around the area. A map download alone cannot make a guide complete. The app also checks the SwiftData snapshot and referenced [topo files](../ios/Kraxler/Kraxler/Core/Persistence/OfflineTopoStore.swift). Staging replacement images before saving the new snapshot keeps the previous guide usable if a refresh fails.

A downloaded area is shared on the device. Saved routes, ticks and pending changes belong to one account. The [sync queue](../ios/Kraxler/Kraxler/Features/Library/LibrarySyncQueue.swift) keeps the latest intended state for each route. If a climber changes their mind while offline, reconnecting sends the final choice. A temporary failure leaves the change pending.

## Deployment and service checks

Hostinger deploys the Node.js API from GitHub’s `main` branch. The [server](../backend/src/server.ts) connects to MongoDB Atlas. [GitHub Actions](../.github/workflows/ci.yml) runs checks independently of deployment. Keeping database and media credentials on the server lets the app use a single API for catalogue and account operations. The signed iPhone app uses HTTPS and ships separately through TestFlight. This lets a backend fix reach installed builds while the API contract stays compatible.

| Read-only check | What a successful response establishes |
|---|---|
| `GET /health` | Express can answer a request. |
| `GET /ready` | Mongoose reports an active MongoDB connection. The optional `Kraxler-Profile-Photos: protected` header reports local image processing and configuration. |
| `GET /ready/account-deletion` | HTTP 200 and `Kraxler-Account-Deletion: identity-first` confirm a database connection and a successful permission check, cached for up to one minute. |

For a failed request, compare these checks with the HTTP status and duration in the server logs. The [operations guide](../backend/README.md) covers credentials, provider configuration and recovery of pending deletions. The [device walkthrough](quality-and-testing.md#physical-iphone-check) covers the complete user journey.
