[← Kraxler](../README.md)

# Architecture and deployment

The iPhone requests catalogue data from Express and fetches tiles and photos directly from Mapbox and Cloudinary. This keeps large media transfers off the API server.

![The iPhone connects to Mapbox, Cloudinary, Firebase Auth and the Express API. Only the API accesses MongoDB Atlas.](images/architecture.svg)

## Where the app reads data

`ClimbingRepository` selects the catalogue source so SwiftUI screens can use the same route model online and offline.

| Data | Online | Offline |
| --- | --- | --- |
| Areas and routes | Express queries MongoDB Atlas | SwiftData snapshots of downloaded areas |
| Topo photos | Cloudinary URLs from route records | Local files referenced by the snapshot |
| Base map | Mapbox styles and tiles | Mapbox tile store |
| Saves and ticks | The signed-in user’s library | Per-account cache and pending edits |

## Download, climb and reconnect

![A download stores tiles, route records and photos separately. Offline ticks enter a local queue and sync after reconnection.](images/offline-guide.svg)

1. **Download.** Mapbox saves a 5 km radius at zoom levels 9–14. Kraxler stages photos before replacing the snapshot so a failed refresh can preserve the previous guide.
2. **Offline.** Search and the map use complete downloads. Accounts on the same phone share guides and keep separate libraries.
3. **Reconnect.** The app sends the latest edit per route. Ticking and undoing a climb offline sends one final state. Temporary failures stay queued.

## Deployment

- **API.** Hostinger deploys the Node.js service from `main` independently of GitHub Actions. Check the running service after deployment.
- **iPhone.** Xcode archives signed builds for TestFlight. The HTTPS API must stay compatible with previously installed versions.

| Request | What HTTP 200 confirms |
| --- | --- |
| `GET /health` | Express can answer requests. |
| `GET /ready` | Mongoose has an active MongoDB connection. |
| `GET /ready/account-deletion` | The database is connected and the Firebase permission check passed. The result is cached for up to one minute. |

On `/ready`, the header `Kraxler-Profile-Photos: protected` confirms local JPEG processing and Cloudinary configuration. The check runs without contacting Cloudinary.
