import { describe, expect, it } from "vitest";
import { describeCatalogue } from "../performance/catalogue.mjs";

const names = ["Cuvier", "Röthelfels", "Buoux", "Peilstein"];
const crags = names.map((name, i) => ({
  name, _id: String(i), type: "climbingArea", location: { coordinates: [i, 48] },
}));
const routes = crags.map(a => ({ _id: "route" + a._id, areaId: a._id, discipline: "sport" }));

describe("Performance catalogue", () => {
  it("counts nested sectors under the crag and picks a stable route regardless of input order", () => {
    const areas = [
      ...crags,
      { _id: "outer", type: "sector", parentAreaId: "0" },
      { _id: "inner", type: "sector", parentAreaId: "outer" },
    ];
    const extra = { _id: "boulder", areaId: "inner", discipline: "bouldering", topos: [{}] };
    const catalogue = describeCatalogue({ areas, routes: [...routes, extra] });
    expect(catalogue.counts).toMatchObject({ crags: 4, sectors: 2, routes: 5, withTopo: 1 });
    expect(catalogue.cases[0]).toMatchObject({ route: "boulder", id: "0", count: 2, total: 6 });
    expect(describeCatalogue({ areas, routes: [extra, ...routes] }).cases).toEqual(catalogue.cases);
  });

  it("rejects orphaned routes, cyclic sectors and missing benchmarks before testing", () => {
    const badRoute = { ...routes[0], areaId: "orphan" };
    const badSector = { _id: "orphan", type: "sector", parentAreaId: "orphan" };
    for (const areas of [crags, [...crags, badSector]]) {
      expect(() => describeCatalogue({ areas, routes: [badRoute] })).toThrow("hierarchy");
    }
    expect(() => describeCatalogue({ areas: crags.slice(1), routes: routes.slice(1) })).toThrow("Cuvier");
  });
});
