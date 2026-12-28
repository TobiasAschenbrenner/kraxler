import { createHash } from "node:crypto";

// Keep the same crags when the surrounding catalogue grows.
const anchors = ["Cuvier", "Röthelfels", "Buoux", "Peilstein"];

export function describeCatalogue({ areas, routes }) {
  const byId = new Map(areas.map(a => [a._id, a]));
  const byCrag = new Map();
  for (const route of routes) {
    let area = byId.get(route.areaId);
    const visited = new Set();
    while (area && area.type === "sector" && !visited.has(area._id)) {
      visited.add(area._id);
      area = byId.get(area.parentAreaId);
    }
    if (area?.type !== "climbingArea") throw new Error("Broken route hierarchy in catalogue.");
    if (!byCrag.has(area._id)) byCrag.set(area._id, []);
    byCrag.get(area._id).push(route);
  }

  const cases = anchors.map(name => {
    const matches = areas.filter(a => a.type === "climbingArea" && a.name === name);
    if (matches.length !== 1) throw new Error("Need one benchmark area named " + name);
    const { _id: id, location } = matches[0];
    const [lon, lat] = location.coordinates;
    const climbs = byCrag.get(id);
    if (!climbs?.length) throw new Error("Missing routes for " + name);
    const first = climbs.toSorted((a, b) => a._id.localeCompare(b._id))[0];
    return {
      name, id, route: first._id, discipline: first.discipline, count: climbs.length, total: areas.length,
      box: [lon - 0.5, lat - 0.5, lon + 0.5, lat + 0.5].join(","),
    };
  });

  return {
    cases,
    counts: {
      crags: areas.filter(a => a.type === "climbingArea").length,
      sectors: areas.filter(a => a.type === "sector").length,
      regions: areas.filter(a => a.type === "region").length,
      routes: routes.length,
      withTopo: routes.filter(r => r.topos?.length).length,
    },
    fingerprint: createHash("sha256").update(JSON.stringify({ areas, routes })).digest("hex"),
  };
}
