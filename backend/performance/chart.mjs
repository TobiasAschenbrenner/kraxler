import { readFile, writeFile } from "node:fs/promises";
import { basename, dirname, join } from "node:path";

const [path, previous] = process.argv.slice(2);
const load = async file => JSON.parse(await readFile(file, "utf8"));
const current = await load(path);
const reference = previous && await load(previous);
const rows = current.stages;
if (reference && (current.burst || reference.burst || reference.seconds !== current.seconds ||
    reference.stages.length !== rows.length ||
    rows.some((r, i) => r.users !== reference.stages[i].users))) {
  throw new Error("Compare runs with the same duration and user counts.");
}

const ink = "#122e48";
const slate = "#4d6477";
const windows = [...new Set(rows.map(row => row.spreadMs))].sort((a, b) => a - b);
const height = (current.burst ? windows.length : rows.length) * 43 + 148;
const y = index => 114 + 43 * index;
const svg = [
  `<svg xmlns="http://www.w3.org/2000/svg" width="932" height="${height}" viewBox="0 0 932 ${height}" role="img" aria-labelledby="title">`,
  current.burst ? '<title id="title">Failure rates by start window on the local API.</title>' :
    '<title id="title">Local API benchmark by active users. Shorter response times and higher throughput are better.</title>',
  `<rect width="932" height="${height}" fill="#f7fafc" rx="18"/>`,
  '<g font-family="Helvetica Neue,Arial,sans-serif" style="font-variant-numeric:tabular-nums">',
];
function label(x, y, text, size = 16, color = ink, anchor = "start", weight = 500) {
  svg.push(`<text x="${x}" y="${y}" font-size="${size}" font-weight="${weight}" fill="${color}" text-anchor="${anchor}">${text}</text>`);
}
function bar(x, y, width, color, size) {
  svg.push(`<rect x="${x}" y="${y}" width="${width.toFixed(2)}" height="${size}" rx="${size / 2}" fill="${color}"/>`);
}
function drawBursts() {
  label(28, 37, "Kraxler   /   New connections", 22, ink, "start", 700);
  label(904, 36, "One request per user   ·   " + Number(rows[0].users) + " users per burst", 16, slate, "end");
  label(28, 83, "Start window", 16, slate);
  label(200, 83, "Failed requests  ·  share of all attempts", 17, ink, "start", 600);
  label(904, 83, "Failures / attempts", 16, slate, "end");
  windows.forEach((ms, i) => {
    const attempts = rows.filter(row => row.spreadMs === ms);
    const total = attempts.reduce((sum, row) => sum + row.requests, 0);
    const failed = attempts.reduce((sum, row) => sum + row.failures, 0);
    label(28, y(i) + 6, ms ? Number(ms) + " ms" : "Immediate", 17, ink, "start", 600);
    bar(200, y(i) - 6, 389, "#e3ebf2", 12);
    if (failed) bar(200, y(i) - 6, 389 * failed / total, "#c55124", 12);
    label(680, y(i) + 6, (100 * failed / total).toFixed(1) + "%", 17, ink, "end", 600);
    label(904, y(i) + 6, failed + " / " + total.toLocaleString("en-US"), 16, ink, "end");
  });
  label(28, height - 23, "Each window spreads the same number of starts over a different time interval.", 15, slate);
}

function drawStages() {
  const describe = run => Number(run.counts.crags) + " areas  ·  " + Number(run.counts.routes) + " routes";
  label(28, 37, "Kraxler   /   Local API", 22, ink, "start", 700);
  label(904, 36, describe(current) + (reference ? "     |     Grey bars   " + describe(reference) : ""), 16, slate, "end");
  label(82, 83, "Users", 16, slate, "end");
  rows.forEach((row, i) => label(82, y(i) + 6, Number(row.users), 17, ink, "end", 600));
  function panel(x, title, metric, color) {
    label(x, 83, title, 17, ink, "start", 600);
    const max = Math.max(...rows.concat(reference?.stages ?? []).map(row => row[metric]));
    const width = value => value / max * 291;
    rows.forEach((row, i) => {
      bar(x, y(i) - 6, 291, "#e3ebf2", 12);
      bar(x, y(i) - 6, width(row[metric]), color, 12);
      if (reference) bar(x, y(i) + 10, width(reference.stages[i][metric]), "#8094a6", 5);
      label(x + 360, y(i) + 6, row[metric].toFixed(1), 16, ink, "end", 600);
    });
  }
  panel(125, "Response time  ·  p95 in ms", "p95Ms", "#1671b8");
  panel(543, "Throughput  ·  requests per second", "perSecond", "#007f77");
  label(28, height - 23, "95% of responses finished within the time shown.", 15, slate);
  const failures = rows.reduce((sum, row) => sum + row.failures, 0);
  const total = rows.reduce((sum, row) => sum + row.requests, 0);
  label(903, height - 23, failures + " failures in " + total.toLocaleString("en-US") + " requests", 15, slate, "end", 600);
}

if (current.burst) drawBursts();
else drawStages();
svg.push("</g></svg>");
await writeFile(join(dirname(path), reference ? "comparison.svg" : basename(path, ".json") + ".svg"), svg.join("\n") + "\n");
