[← Kraxler](../../README.md)

# Map and API performance

**All 27,971 paced requests passed** across eight stages with up to 500 simulated users on the expanded catalogue. When 500 connections opened at once, **42.2% failed** in the first burst run.

These are local API results. One Apple M2 ran k6, Express and a temporary MongoDB instance. The timings exclude the hosted network, iPhone rendering, map tiles and images.

## Map rendering

- **Pan.** The app reuses data beyond the screen edges, waits 130 ms before fetching a new region and discards stale responses.
- **Zoom.** Route summaries load at zoom 15, or earlier for filtering. At zoom 16, route-specific coordinates become dots. Approximate locations stay grouped at the area pin.
- **Filter.** Kraxler groups pins only near the current view. Clearing filters after zooming in therefore skips distant cached routes.

## Paced browsing

Each 30-second stage used pauses of 0.6–1.4 seconds between actions. **p95** is the time within which 95% of requests finished.

![Eight load stages from 1 to 500 active users. At 500 users, p95 rose from 2.9 to 43.2 ms while throughput remained close to 475 requests per second.](comparison.svg)

| At 500 active users | Original | Expanded |
| --- | ---: | ---: |
| Climbing areas | 40 | 349 |
| Routes | 403 | 5,432 |
| Mean response time | 1.38 ms | 10.67 ms |
| p95 response time | 2.9 ms | 43.2 ms |
| Requests per second | 477.0 | 472.7 |
| Failed requests | 0 of 14,974 | 0 of 14,826 |

**Map summaries were the slowest request.** For the same view around Cuvier, the uncompressed response grew from 13 routes (4.1 kB) to 1,995 (702.1 kB). At 500 users, p95 for this endpoint rose from 4.0 to 79.1 ms.

## Connection bursts

Each trial opened 500 connections and sent one request per connection. Each failure rate covers three trials (1,500 attempts).

| Time to open all connections | Original | Original repeat | Expanded | Expanded repeat |
| --- | ---: | ---: | ---: | ---: |
| Immediately | 35.8% | 46.5% | 42.2% | 44.9% |
| 100 ms | 28.8% | 25.9% | 52.5% | 49.6% |
| 1 second | 0% | 0% | 0% | 0% |

**All 12 trials passed when connections opened over one second.** Across both expanded runs, k6 reported 2,838 connection errors and Express received 2,833 fewer requests than k6 sent. That points to connection setup as the likely bottleneck. The API passed its readiness check after every trial.

<details>
<summary>Reproduce the measurements</summary>

Use Node.js 24.12.0, k6 2.4.0 and the backend dependencies. The runner starts MongoDB 8.2.6 locally. From `backend/`, place a catalogue export with `areas`, `routes` and string IDs in the ignored `performance/local/` directory.

The benchmark requires Cuvier, Röthelfels, Buoux and Peilstein. The development seed includes only the first two. Each area exercises eight requests covering the map, summaries, discovery, search, route lists, filters, route detail and download preparation.

```sh
npm run perf -- performance/local/expanded.json --smoke
npm run perf -- performance/local/expanded.json
npm run perf -- performance/local/expanded.json --burst
```

The targets are mean below 200 ms, p95 below 500 ms and fewer than 1% failed requests. A missed threshold returns a nonzero exit code and preserves results. A paced run stops at 5% failures or a failed readiness check.

To graph a paced run, replace the example path with the one printed by the runner. For a burst chart, pass only the burst results path.

```sh
node performance/chart.mjs coverage/load-XXXXXX/results.json ../docs/performance/baseline.json
```

The original measurements, repeats and response sizes are in `docs/performance/`.

</details>
