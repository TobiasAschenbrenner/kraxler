[Kraxler](../README.md) / Database

# Database design and recovery

**One shared catalogue, one library per account.** A climber can save a route and later tick it without changing the route other people see. MongoDB stores the two choices on the same personal record.

The [expanded test catalogue](performance/expanded.json) contains **349 crags, 39 sectors, 55 regions and 5,432 routes**. Of those routes, 3,461 reference a topo. The smaller [development seed](../backend/src/database/seed.ts) makes local setup repeatable.

![Core catalogue and personal data relationships](images/data-model.svg)

MongoDB holds the documents. `userId` is the external Firebase UID. Each route embeds topo references and grade data. Image bytes live in Cloudinary.

## Documents and indexes

| User action | Stored data and index | Why |
|---|---|---|
| Open an area | [Area](../backend/src/modules/areas/area.model.ts) · `parentAreaId` | One hierarchy supports regions, crags and optional sectors. The API includes climbs in child sectors. |
| Explore the map | Area and [Route](../backend/src/modules/routes/route.model.ts) · `location: 2dsphere` | GeoJSON points store longitude first. The same bounding box can find crags and individual starts. |
| Browse a crag by grade | Route · `(areaId, grade.rank, name)` and unique `(areaId, name)` | The route embeds its grade, styles and topo references so it can be read as a unit. A numeric rank supports ordering within a scale. Two areas can have routes with the same name. |
| Save or tick | [PersonalRoute](../backend/src/modules/personal-routes/personal-route.model.ts) · unique `(userId, routeId)` and `(userId, updatedAt ↓)` | One atomic update preserves the first `tickedAt` across concurrent requests. Clearing both flags removes the record. [Library tests](../backend/test/personal-routes.integration.test.ts) exercise both paths. |
| Set climbing preferences | [UserProfile](../backend/src/modules/profile/profile.model.ts) · unique `userId` | The profile embeds disciplines, grade scales and ranges because the app reads them together. |
| Delete an account | [AccountActivity](../backend/src/modules/deletion/account-deletion.ts) | Indexed `writerFor` and `checkAfter` coordinate writes and retries. The TTL index expires records with `expiresAt`. Pending deletion jobs survive a restart until resolved. |

**A pin and a route start mean different things.** A route can inherit the location of its sector or crag. The app uses `locationPrecision` to decide whether to draw a route dot. The [map query](../backend/src/modules/routes/map-routes.ts) combines routes belonging to visible crags with routes inside the viewport. This keeps a climb visible when its crag centre falls just outside the map.

The [importer](../backend/src/database/import-climbing-sample.ts) checks parent references, hierarchy cycles and discipline consistency before writing. [Import tests](../backend/test/climbing-import.integration.test.ts) cover invalid packages and repeated imports.

## Data on the phone

The [offline store](../ios/Kraxler/Kraxler/Core/Persistence/OfflineClimbingStore.swift) saves a snapshot of the crag and routes in SwiftData. The snapshot points to local topo files. Mapbox manages map regions separately. The [library cache](../ios/Kraxler/Kraxler/Core/Persistence/LibraryCache.swift) keys the library and pending edits by account ID, so another person using the same device gets their own state.

## Recovery

| Situation | Mechanism | Evidence |
|---|---|---|
| A database member becomes unavailable | The Atlas Free connection advertises three hosts in a [replica set](https://www.mongodb.com/docs/manual/replication/). | Deployment configuration |
| A catalogue import needs reversing | Before an applied import, the [importer](../backend/src/database/import-climbing-sample.ts) writes a new JSON file with area and route IDs and topo references. | [Import tests](../backend/test/climbing-import.integration.test.ts) |
| The catalogue needs rebuilding | The [restore check](../backend/performance/recovery.mjs) loads an empty local database, compares its records and exercises the API. | **443 area records and 5,432 routes matched. All 32 API checks passed.** |

Replication protects availability. A separate export keeps a copy of the catalogue from before an import. The restore check covers shared catalogue documents. Profile data, personal libraries, Firebase identities and the image files themselves have separate lifecycles. Keeping the original route IDs preserves the references from personal libraries.

To repeat the check, place the catalogue export in the ignored `backend/performance/local/` directory and follow the [test setup](performance/README.md#repeat-the-measurements). From `backend/` run

```sh
npm run perf -- performance/local/expanded.json --restore
```
