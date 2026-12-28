import { execFile } from "node:child_process";
import { once } from "node:events";
import { mkdir, mkdtemp, readFile, writeFile } from "node:fs/promises";
import { cpus } from "node:os";
import { fileURLToPath } from "node:url";
import { promisify } from "node:util";
import { MongoMemoryServer } from "mongodb-memory-server-core";
import { describeCatalogue } from "./catalogue.mjs";

const [file, mode] = process.argv.slice(2);
if (!file || (mode && !["--smoke", "--restore", "--burst"].includes(mode))) {
  throw new Error("Use npm run perf -- /path/to/catalogue.json [--smoke|--restore|--burst]");
}
const data = JSON.parse(await readFile(file, "utf8"));
const { cases, counts, fingerprint } = describeCatalogue(data);
const execute = promisify(execFile);
const journey = fileURLToPath(new URL("./journey.js", import.meta.url));
const k6Env = { PATH: process.env.PATH };
const k6 = (await execute("k6", ["version"], { env: k6Env })).stdout.trim();
const burst = mode === "--burst";
const seconds = 30;
const mongoVersion = "8.2.6";
const report = {
  runAt: new Date().toISOString(), node: process.version, k6, mongoVersion,
  cpu: cpus()[0]?.model, ...(burst ? { burst: true } : { seconds }), counts, fingerprint, stages: [],
};

async function measure(port, users, spreadMs = 0) {
  const args = ["run", "--quiet", "--no-usage-report", "--address", "",
    "--env", "PORT=" + port, "--env", "CASES=" + JSON.stringify(cases),
    "--env", "BURST=" + Number(burst && users > 0), "--env", "SPREAD_MS=" + spreadMs,
    "--env", "USERS=" + users, "--env", "SECONDS=" + seconds, journey];
  let output;
  try {
    output = (await execute("k6", args, { env: k6Env, timeout: (seconds + 45) * 1000 })).stdout;
  } catch (error) {
    // Exit 99 means a threshold was missed. Preserve the measurements.
    if (error.code !== 99 || users === 0) throw error;
    output = error.stdout;
    console.error(error.stderr.split("\n")[0]);
    process.exitCode = 1;
  }
  const metrics = JSON.parse(output);
  if (!metrics.requests || Object.values(metrics.steps).some(s => !s.samples) ||
      Object.values(metrics.steps).reduce((n, s) => n + s.samples, 0) !== metrics.requests) {
    throw new Error("Incomplete k6 response measurements.");
  }
  return { users, ...metrics };
}

// No .env, public server entry point, reconciliation job or external DB target.
process.env.NODE_ENV = "test";
const mongo = await MongoMemoryServer.create({
  binary: { version: mongoVersion }, instance: { ip: "127.0.0.1" },
});
let server;
try {
  process.env.MONGODB_URI = mongo.getUri("kraxler_perf");
  const { app } = await import("../dist/app.js");
  const { AreaModel } = await import("../dist/modules/areas/area.model.js");
  const { RouteModel } = await import("../dist/modules/routes/route.model.js");
  const { connectToDatabase } = await import("../dist/database/mongo.js");
  await connectToDatabase(process.env.MONGODB_URI);
  await Promise.all([AreaModel.init(), RouteModel.init()]);
  await AreaModel.insertMany(data.areas);
  await RouteModel.insertMany(data.routes);
  console.info("Temporary MongoDB", counts);
  if (mode === "--restore") {
    const { rehearseRestore } = await import("./recovery.mjs");
    await rehearseRestore(mongo);
  }
  server = app.listen(0, "127.0.0.1");
  await once(server, "listening");
  const { port } = server.address();
  async function checkReady() {
    const res = await fetch("http://127.0.0.1:" + port + "/ready", { signal: AbortSignal.timeout(5000) });
    if (!res.ok || (await res.json()).status !== "ready") throw new Error("API unavailable.");
  }
  await checkReady();
  const warmup = await measure(port, 0);
  console.info(warmup.requests + " warm-up checks passed.");
  if (!mode || burst) {
    await mkdir("coverage", { recursive: true });
    const output = (await mkdtemp("coverage/load-")) + "/results.json";
    console.info("Local results in " + output);
    // Each burst starts a fresh k6 process with new TCP connections.
    const stages = burst
      ? [0, 100, 1000, 1000, 0, 100, 100, 1000, 0].map(spreadMs => ({ users: 500, spreadMs }))
      : [1, 5, 10, 25, 50, 100, 250, 500].map(users => ({ users }));
    let received = 0;
    server.prependListener("request", () => { received++; });
    for (const { users, spreadMs } of stages) {
      received = 0;
      const row = await measure(port, users, spreadMs);
      row.reachedAPI = received;
      if (burst) row.spreadMs = spreadMs;
      if (burst && row.requests !== users) throw new Error("Incomplete burst.");
      report.stages.push(row);
      await writeFile(output, JSON.stringify(report, null, 2) + "\n");
      console.info(users, "users", burst ? spreadMs + " ms spread" : row.perSecond.toFixed(1) + " req/s",
        row.p95Ms.toFixed(1), "ms p95", row.failures, "failed of", row.requests, received, "reached API");
      await checkReady();
      if (!burst && row.failures / row.requests >= 0.05) throw new Error("Stopped at 5% failures.");
    }
  }
} finally {
  if (server?.listening) await new Promise(resolve => server.close(resolve));
  try {
    const { disconnectFromDatabase } = await import("../dist/database/mongo.js");
    await disconnectFromDatabase();
  } finally {
    await mongo.stop();
  }
}
