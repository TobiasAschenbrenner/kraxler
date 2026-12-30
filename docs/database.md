[← Kraxler](../README.md)

# Database design and recovery

MongoDB separates the shared catalogue from each climber’s library. Saving or ticking a route updates a personal record keyed by the Firebase user ID (UID) and route ID.

![MongoDB collections and selected fields. Routes reference areas, personal routes reference routes, and account records use the external Firebase UID.](images/data-model.svg)

Lines connect references to IDs. Indented fields belong to embedded documents. The diagram shows selected fields.

## Catalogue

The seed links **Fontainebleau** (region) → **Cuvier** (climbing area) → **Bas Cuvier** (sector) → **La Marie Rose** (route).

- **Hierarchy.** An index on `Area.parentAreaId` lets the API find child sectors and include their routes when opening a climbing area.
- **Routes.** Each document embeds the grade, styles and topo references. Cloudinary stores the photos. The unique index `(areaId, name)` allows names to repeat across areas. `(areaId, grade.rank, name)` supports grade ordering.
- **Location.** Both collections use `2dsphere` indexes on GeoJSON points, longitude first. Only `locationPrecision = "route"` identifies an individual start. Other routes use the crag or sector location.

## Personal data

| Document | Storage rule |
| --- | --- |
| `PersonalRoute` | Unique by `(userId, routeId)`. An index on `(userId, updatedAt)` supports recent changes. |
| `UserProfile` | One document per UID. The app reads preferences and grade ranges together, so the profile embeds them. |
| `AccountActivity` | `writerFor` tracks active writes. `checkAfter` schedules retries. A TTL index removes records with an elapsed `expiresAt`. |

The API accepts `isSaved` and `isTicked` together. An atomic update stores the save flag and a `tickedAt` timestamp. Retries preserve the first tick. Setting both flags to `false` deletes the record.

## Recovery

Atlas replicates the database for availability. Before an import, Kraxler exports the catalogue with its original IDs so a restore preserves library references.

A restore into an empty local database matched all records. **All 32 API checks passed.**

- **443 area records** — 55 regions, 349 climbing areas and 39 sectors
- **5,432 routes** — 3,461 with at least one topo reference

<details>
<summary>Validate a catalogue and rehearse a restore</summary>

Run from `backend/` with a separate data package. Validation checks the hierarchy, route fields and media references without connecting to MongoDB.

```sh
npm run import:climbing -- --data /path/to/data.json --media /path/to/media.json
```

For an intentional import, verify `MONGODB_URI` and append `--apply --backup /path/to/before.json`. Use a new backup filename.

The backup contains catalogue records and media references only. Account data, Firebase identities and image files are stored separately.

To test recovery, use a full catalogue export and the k6 setup in the [performance guide](performance/README.md).

```sh
npm run perf -- performance/local/expanded.json --restore
```

This command tests restoration in a disposable database. It leaves the configured database untouched.

</details>
