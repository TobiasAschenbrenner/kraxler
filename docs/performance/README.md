# Catalogue performance and recovery

**All 28,150 paced requests passed on the local API.** Starting 500 connections together produced a 35.8% failure rate. Spreading the same starts over one second gave 100% success across three trials.

## Paced browsing

![Response time and throughput for 1 to 500 simulated users](baseline.svg)

Each stage lasted 30 seconds. Users paused 0.6–1.4 seconds between actions. At 500 users, the API served 477 requests per second and completed 95% of responses within 2.9 ms (p95).

**Why did p95 fall?** One user made 30 requests, compared with 14,974 at 500 users. Starting with 500 users reproduced the pattern. With just one user, changing the pause from 1 ms to normal browsing and back moved p95 from 2.6 to 11.8 to 2.5 ms. Request frequency alone reproduced the effect on this machine.

## Sudden arrivals

![Failed requests for 500 new connections started immediately, over 100 ms or over one second](burst.svg)

Each user sent one request. Across three immediate bursts, 963 of 1,500 requests succeeded. Across all nine trials, k6 recorded 969 connection errors. The API passed its readiness check after every trial.

<details>
<summary>Method and measurements</summary>

- **Setup** · k6, Express and a temporary MongoDB instance ran on one Apple M2. [Request duration](https://grafana.com/docs/k6/latest/using-k6/metrics/reference/) covers sending the request, waiting and receiving the response.
- **Catalogue** · 40 crags, 24 sectors, 2 regions and 403 routes reconstructed from public API responses and import files.
- **Checks** · Map bounds, route summaries, discovery, search, area lists, filters, route details and download preparation. Each request checks status and data. A download starts with the area’s route list.
- **Targets** · Mean below 200 ms, p95 below 500 ms and fewer than 1% failed requests. All eight paced stages met all three targets.

[Paced results](baseline.json) · [Burst results](burst.json) · [Timing checks](timing-checks.json) · [Test script](../../backend/performance/journey.js)

</details>

## Database and recovery

| Feature | Implementation |
|---|---|
| Replication | Kraxler runs on Atlas Free. Its [replica set](https://www.mongodb.com/docs/manual/replication/) advertises three hosts. |
| Catalogue backup | The [importer](../../backend/src/database/import-climbing-sample.ts) saves areas and routes, including IDs and topo references, to a new JSON file before applying changes. |
| Restore test | We restored all 469 records into an empty local database. Every document matched the original and all 32 API checks passed. |

<details>
<summary>Repeat after adding areas and routes</summary>

From `backend/`, use Node 22+, project dependencies and [k6](https://grafana.com/docs/k6/latest/set-up/install-k6/). Put the full JSON catalogue in the Git-ignored `performance/local/` folder. Use the [pre-import backup format](../../backend/src/database/import-climbing-sample.ts) with `areas`, `routes` and string IDs. Retain Cuvier, Röthelfels, Buoux and Peilstein.

```sh
npm run perf -- performance/local/expanded.json --restore
npm run perf -- performance/local/expanded.json
node performance/chart.mjs coverage/load-XXXXXX/results.json ../docs/performance/baseline.json
npm run perf -- performance/local/expanded.json --burst
```

Substitute the printed path for the paced run. Grey bars show the original baseline. To graph bursts, pass just the burst results path to the same chart command.

`--smoke` runs the 32 checks alone. A missed threshold returns a nonzero exit code and preserves measurements. Paced runs stop at 5% failures or a failed readiness check.

</details>
