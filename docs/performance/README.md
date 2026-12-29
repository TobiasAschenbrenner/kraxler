[Kraxler](../../README.md) / Performance

# Map loading and API performance

**All 27,971 paced requests passed with 5,432 routes.** At 500 simulated users, throughput fell 0.9% and the time to complete 95% of requests rose from 2.9 to 43.2 ms. Opening 500 connections at once still caused failures.

These are **local API measurements**. The first test models browsing with pauses. The second isolates a rush of new connections. The two tests answer different questions.

## How the app limits map work

| When | What Kraxler does |
|---|---|
| You pan the map | [MapCanvas](../../ios/Kraxler/Kraxler/Features/Map/MapCanvas.swift) waits 130 ms before fetching. The [marker store](../../ios/Kraxler/Kraxler/Features/Map/MapMarkerStore.swift) reuses a padded window and rejects stale results. |
| You zoom in | Area pins appear first. [Route summaries](../../backend/src/modules/routes/map-routes.ts) load at zoom 15, or earlier for filters. [Route dots](../../ios/Kraxler/Kraxler/Features/Map/MarkerLayout.swift) appear at zoom 16 for precise starts. |
| You filter or open a route | One summary request covers the visible crags and their sectors. It carries filter fields and coordinates. Descriptions and topo media load separately. |

## Paced browsing

Users paused 0.6–1.4 seconds between actions. Both catalogues passed all eight stages.

![Response time and throughput with 403 and 5,432 routes, from 1 to 500 active users](comparison.svg)

| At 500 active users | Original | Expanded |
|---|---:|---:|
| Climbing areas / routes | 40 / 403 | 349 / 5,432 |
| Mean response time | 1.38 ms | 10.67 ms |
| 95th percentile (p95) | 2.9 ms | 43.2 ms |
| Requests per second | 477.0 | 472.7 |
| Failed requests | 0 / 14,974 | 0 / 14,826 |

**Map route summaries took the longest at 500 users** with a p95 of 79.1 ms, up from 4.0 ms. The same map view around Cuvier returned 1,995 routes (702.1 kB of uncompressed JSON) versus 13 (4.1 kB) in the original catalogue.

At 500 users, the 0.6–1.4 second pauses dominated each browsing cycle. This helps explain why throughput stayed similar as response times increased. The p95 is the response time that 95% of requests meet or beat. It measures the API response, excluding map rendering and image downloads.

## Sudden arrivals

Each cell shows the share of requests that failed across three trials of 500 new connections. Each connection sent one request. We repeated the tests back to back to check for variation.

| Time to start 500 connections | [Original](burst.svg) | [Expanded](expanded-burst.svg) | Original repeat | Expanded repeat |
|---|---:|---:|---:|---:|
| All at once | 35.8% | 42.2% | 46.5% | 44.9% |
| 100 ms | 28.8% | 52.5% | 25.9% | 49.6% |
| 1 second | 0% | 0% | 0% | 0% |

**The 100 ms window showed the clearest difference.** Roughly half the connections failed with the larger catalogue in both runs. Immediate bursts varied between runs. All 12 one-second trials succeeded, with 500 requests per trial.

Across both expanded runs, k6 recorded 2,838 connection errors. Express logged 2,833 fewer requests than k6 sent. The API passed its readiness check after every trial. Most failed connections left no matching Express request. The counts narrow the investigation to connection setup. They provide no direct measurement of Atlas or Hostinger capacity.

<details>
<summary>Method and measurements</summary>

- **Setup** · k6 2.4.0, Node 24.12.0, Express and temporary MongoDB 8.2.6 on one Apple M2. These figures measure the local catalogue API. [Request duration](https://grafana.com/docs/k6/latest/using-k6/metrics/reference/) covers sending the request, waiting and receiving the response.
- **Data** · The original catalogue came from public API responses and import files. The expanded import includes 349 climbing areas, 39 sectors, 55 regions and 5,432 routes, including 3,461 with topos.
- **Workload** · Both runs used eight 30-second stages with the same map bounds and route IDs at Cuvier, Röthelfels, Buoux and Peilstein.
- **Checks** · Map bounds, route summaries, discovery, search, area lists, filters, route details and download preparation. Each request checks status and data. Download preparation reads the area’s route list. Images and map tiles load separately.
- **Targets** · Mean below 200 ms, p95 below 500 ms and fewer than 1% failed requests.

[Original paced results](baseline.json) · [Expanded paced results](expanded.json) · [Original bursts](burst.json) · [Expanded bursts](expanded-burst.json) · [Response sizes and repeat trials](additional-checks.json) · [Test script](../../backend/performance/journey.js)

On the original catalogue, changing one user's pause from 1 ms to normal browsing and back moved p95 from 2.6 to 11.8 to 2.5 ms. [Timing checks](timing-checks.json) show how request frequency affected the measurements.

</details>

## Repeat the measurements

For the data model and the separate restore result, see [Database and recovery](../database.md#recovery).

<details>
<summary>Local setup and commands</summary>

From `backend/`, use Node 24.12.0, project dependencies and [k6 2.4.0](https://grafana.com/docs/k6/latest/set-up/install-k6/). Put the full JSON catalogue in the Git-ignored `performance/local/` folder. Use the [pre-import backup format](../../backend/src/database/import-climbing-sample.ts) with `areas`, `routes` and string IDs. Retain Cuvier, Röthelfels, Buoux and Peilstein.

```sh
npm run perf -- performance/local/expanded.json --restore
npm run perf -- performance/local/expanded.json
node performance/chart.mjs coverage/load-XXXXXX/results.json ../docs/performance/baseline.json
npm run perf -- performance/local/expanded.json --burst
```

Substitute the printed path for the paced run. Grey bars show the original baseline. To graph bursts, pass just the burst results path to the same chart command.

`--smoke` runs the 32 checks alone. A missed threshold returns a nonzero exit code and preserves measurements. Paced runs stop at 5% failures or a failed readiness check.

</details>
