# Try the catalogue API

1. Import [Kraxler API](Kraxler%20API.postman_collection.json) into Postman. Set the collection’s `baseUrl` to the [running server](../backend/README.md#local-development).
2. Run **Health**, then use **Areas** with `bbox` in west, south, east, north order. Copy a returned climbing area ID into `areaId`.
3. Use **Routes** to list its climbs. Copy one ID into `routeId` for the detail request. Try **Search** with `searchQuery`.

Use IDs and coordinates from the same catalogue. Keep credentials and local environment files out of the repository.
