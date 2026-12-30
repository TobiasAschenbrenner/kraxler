[← Kraxler](../README.md)

# Try the catalogue in Postman

Start the [local API](../README.md#run-locally) with the development seed. Import `postman/Kraxler API.postman_collection.json`. Set `baseUrl` to `http://localhost:3000`.

## Follow one route

1. **Health.** Run **Liveness** and **Readiness**. Both should return `200`.
2. **Areas.** Run **List areas in map bounds** with `bbox` set to `2,48,12,50`. Copy the ID of **Cuvier** into `areaId`.
3. **Routes.** Run **List routes for area** with the default filters. Expect three boulders. Copy the ID of **La Marie Rose** into `routeId` and run **Get route details**.
4. **Search.** Run **Search areas and routes** with `searchQuery` set to `Cuvier`. Expect the climbing area **Cuvier** and its sector **Bas Cuvier**.

If a request returns an empty list or `404`, refresh both IDs from the current database. Different seed installations generate different IDs.
