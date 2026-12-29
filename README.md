# Kraxler

**An iPhone climbing guide for places without reception.** Find an area, choose a climb and download its map, routes and available topos before leaving home. At the wall, open the guide in airplane mode, save a project or tick a climb. Kraxler syncs the changes when the connection returns.

[Quick start](#run-locally) · [Device walkthrough](docs/quality-and-testing.md#physical-iphone-check) · [Documentation](#documentation)

| Find a downloaded area | Locate the route | Tick a climb |
|:---:|:---:|:---:|
| <img src="docs/images/offline-search.png" width="240" alt="Offline Search showing downloaded Cuvier and suggested climbs"> | <img src="docs/images/route-map.png" width="240" alt="La Marie-Rose route card below the map of Cuvier"> | <img src="docs/images/postmark.png" width="240" alt="An illustrated stamp confirms a tick for Fight Gravity"> |

*Screens from [simulator tests](docs/quality-and-testing.md) using sample data.*

## Explore the guide

- **Discover** nearby areas and suggested climbs based on discipline and grade. Search by name or filter by style, grade, length and pitch count.
- **Read the map** from a cluster of areas down to individual route starts. Routes with approximate coordinates stay grouped under their crag.
- **Build a library** of saved and completed climbs, grouped by area. Sign in with email, Apple or Google and keep preferences across sessions.
- **Go offline** with a map around the chosen crag, climbing information and available topo images. Offline search draws from the downloaded areas.

The [expanded catalogue used for testing](docs/performance/expanded.json) has **349 climbing areas and 5,432 routes**, including **3,461 with topos**. A small seed dataset ships with the backend.

## Documentation

| Question | Guide |
|---|---|
| How does a download survive a restart and sync later? | [Architecture and deployment](docs/architecture.md) |
| How do area hierarchies, route coordinates and personal libraries fit together? | [Database design and recovery](docs/database.md) |
| How are accounts, profile photos and deletion protected? | [Security and threat model](docs/security.md) |
| What keeps the code maintainable and how is it tested? | [Clean code and automated testing](docs/quality-and-testing.md) |
| What changed when the catalogue grew from 403 to 5,432 routes? | [Map loading, load tests and graphs](docs/performance/README.md) |

## Run locally

### 1. Start the catalogue API

Use Node.js 24, npm 11 and a running MongoDB instance. Clone the project and create a local configuration file.

```sh
git clone https://github.com/TobiasAschenbrenner/kraxler.git
cd kraxler/backend
npm ci
cp -n .env.example .env
```

Set `MONGODB_URI` in `.env` to a **development database**. For a local MongoDB instance, use `mongodb://127.0.0.1:27017/kraxler`. Then run

```sh
npm run seed
npm run dev
```

Once [readiness](http://localhost:3000/ready) returns HTTP 200, [search for Cuvier](http://localhost:3000/api/v1/search?q=cuvier). Expect two area results. The [Postman collection](postman/README.md) covers more queries. The seed creates or updates six area records and five routes around Cuvier and Röthelfels. You can repeat it without duplicating those records.

To use private endpoints, set `FIREBASE_PROJECT_ID` and configure Firebase Admin with `gcloud auth application-default login` or `GOOGLE_APPLICATION_CREDENTIALS` pointing to a private service-account file. [Backend setup](backend/README.md) covers email links, Cloudinary uploads and deletion permissions.

### 2. Run the iPhone app

Use Xcode 27+ and an iOS 26+ simulator or iPhone. The fixture tests in the [test guide](docs/quality-and-testing.md#repeat-the-checks) run without a personal map token or a live account.

1. Create `ios/Kraxler/Config/MapboxSecrets.xcconfig` with `MAPBOX_ACCESS_TOKEN = your_public_mapbox_access_token`. Git ignores this file and `backend/.env`.
2. The app defaults to the hosted HTTPS API. To use your own project, set `defaultBaseURL` in [APIClient.swift](ios/Kraxler/Kraxler/Core/Networking/APIClient.swift) to your server. A simulator can use `http://localhost:3000`.
3. Match the Firebase project on both sides. For your own project, replace `GoogleService-Info.plist`, update the Google URL scheme in [Info.plist](ios/Kraxler/Kraxler/Info.plist) and enable the sign-in providers. Apple sign-in requires the corresponding App ID capability and an active developer membership.
4. Open `ios/Kraxler/Kraxler.xcodeproj`, select **Kraxler**, choose a destination and press **⌘R**. Choose your signing team for a physical device. See the [iOS guide](ios/README.md) for design and device checks.

### 3. Verify the build

From `backend/`, run `npm run lint && npm run typecheck && npm run build && npm test`. In Xcode use **Product → Test** (**⌘U**). The [CI workflow](.github/workflows/ci.yml) and [local test guide](docs/quality-and-testing.md) cover the same API checks and a shorter simulator run.

<details>
<summary>Validate a larger catalogue</summary>

The larger catalogue and media associations use a separate data package. From `backend/` run

```sh
npm run import:climbing -- --data /path/to/data.json --media /path/to/media.json
```

This validates the package. To apply it to the selected database, add `--apply --backup /path/to/backup.json` with a new filename. Source links and credits stay with the data package. See [recovery](docs/database.md#recovery).

</details>

## Project context

Kraxler is a solo university capstone and Mobile App Development project. The [iOS app](ios/Kraxler/) uses Swift, SwiftUI, Core Location, SwiftData and Mapbox. The [API](backend/src/) uses Node.js, TypeScript, Express and Mongoose with MongoDB Atlas. Firebase handles authentication, Cloudinary hosts images and Hostinger runs the API.

## Use of AI tools

AI tools were used to support implementation, discuss architecture and refactoring
options, understand errors and reason about native iOS development, MongoDB data
modelling, authentication and offline storage. They also supported testing and
project documentation. All implementation decisions and final validations were
performed by the author.
