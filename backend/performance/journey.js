import { sleep } from "k6";
import http from "k6/http";
import { Counter, Rate, Trend } from "k6/metrics";

const port = Number(__ENV.PORT);
if (!Number.isInteger(port) || port < 1 || port > 65535) throw new Error("Missing local API port.");
const cases = JSON.parse(__ENV.CASES);
const smoke = __ENV.USERS === "0";
const burst = __ENV.BURST === "1";
const failed = new Rate("invalid_response");

const networkErrors = new Counter("network_errors");
const statusErrors = new Counter("status_errors");
const contentErrors = new Counter("content_errors");

const steps = {
  map: c => "/areas?bbox=" + c.box,
  summaries: c => "/map-routes?bbox=" + c.box,
  discovery: () => "/areas?bbox=-180,-90,180,90",
  search: c => "/search?q=" + encodeURIComponent(c.name),
  area: c => "/areas/" + c.id + "/routes",
  filter: c => "/areas/" + c.id + "/routes?discipline=" + c.discipline,
  detail: c => "/routes/" + c.route,
  download: c => "/areas/" + c.id + "/routes",
};
const names = Object.keys(steps);
const timings = Object.fromEntries(names.map(name => [name, new Trend("time_" + name, true)]));

export const options = {
  ...(smoke ? { iterations: cases.length * names.length, vus: 1 } : burst ? {
    scenarios: { burst: { executor: "per-vu-iterations", vus: Number(__ENV.USERS), iterations: 1 } },
  } : {
    vus: Number(__ENV.USERS), duration: __ENV.SECONDS + "s",
  }),
  maxRedirects: 0,
  summaryTrendStats: ["avg", "p(95)", "count"],
  thresholds: smoke ? { invalid_response: ["rate==0"] } : {
    http_req_duration: ["avg<200", "p(95)<500"],
    invalid_response: ["rate<0.01"],
  },
};

function valid(name, c, data) {
  switch (name) {
    case "map": return data.some(a => a.id === c.id);
    case "summaries": return data.some(e => e.climbingAreaId === c.id && e.route.id === c.route);
    case "discovery": return data.length === c.total && data.some(a => a.id === c.id);
    case "search": return data.areas.some(a => a.id === c.id);
    case "detail": return data.id === c.route && data.climbingArea.id === c.id;
    case "filter": return data.some(r => r.id === c.route) && data.every(r => r.discipline === c.discipline);
    default: return data.length === c.count && data.some(r => r.id === c.route);
  }
}

// One action per iteration. Stagger users across the same eight steps.
export default function () {
  const seat = __VU - 1;
  if (burst && Number(__ENV.SPREAD_MS)) sleep(seat / Number(__ENV.USERS) * Number(__ENV.SPREAD_MS) / 1000);
  if (!smoke && !burst && __ITER === 0) sleep((seat * 0.618) % 1);
  const position = __ITER + seat % names.length;
  const name = names[position % names.length];
  const c = cases[(Math.floor(position / names.length) + Math.floor(seat / names.length)) % cases.length];
  const response = http.get("http://127.0.0.1:" + port + "/api/v1" + steps[name](c),
    { tags: { name }, timeout: "5s", redirects: 0 });
  timings[name].add(response.timings.duration);
  let ok = false;
  try {
    ok = response.status === 200 && valid(name, c, response.json("data"));
  } catch {
    // Invalid JSON and unexpected response shapes count as failures too.
  }
  failed.add(!ok);
  networkErrors.add(response.status === 0 ? 1 : 0);
  statusErrors.add(response.status !== 0 && response.status !== 200 ? 1 : 0);
  contentErrors.add(response.status === 200 && !ok ? 1 : 0);
  if (!ok && smoke) console.error("Failed " + name + " for " + c.name + " (" + response.status + ")");
  if (!smoke && !burst) sleep(0.6 + ((seat * 13 + __ITER * 7) % 9) / 10);
}

export function handleSummary({ metrics }) {
  const values = key => metrics[key].values;
  const summary = {
    requests: values("http_reqs").count,
    perSecond: values("http_reqs").rate,
    failures: values("invalid_response").passes,
    networkErrors: values("network_errors").count,
    statusErrors: values("status_errors").count,
    contentErrors: values("content_errors").count,
    meanMs: values("http_req_duration").avg,
    p95Ms: values("http_req_duration")["p(95)"],
    steps: Object.fromEntries(names.map(name => {
      const t = values("time_" + name);
      return [name, { samples: t.count, p95Ms: t["p(95)"] }];
    })),
  };
  return { stdout: JSON.stringify(summary) };
}
