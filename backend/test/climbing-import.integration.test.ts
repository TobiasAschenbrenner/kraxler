import { Types } from "mongoose";
import request from "supertest";
import { afterEach, describe, expect, it } from "vitest";

import { app } from "../src/app.js";
import { attachTopoMedia, importConnectedDataset, validateDataset, type Dataset } from "../src/database/import-climbing-sample.js";
import { useTestDatabase } from "./support/database.js";
import { AreaModel } from "../src/modules/areas/area.model.js";
import { requiredGradeRank } from "./support/grade.js";
import { RouteModel } from "../src/modules/routes/route.model.js";

useTestDatabase(AreaModel, RouteModel);
afterEach(async () => { await Promise.all([AreaModel.deleteMany({}), RouteModel.deleteMany({})]); });

const sample = (): Dataset => {
  const areaId = new Types.ObjectId().toString();
  const sectorId = new Types.ObjectId().toString();
  return {
    formatVersion: 1,
    areas: [
      { _id: areaId, name: "Röthelfels", type: "climbingArea", location: { type: "Point", coordinates: [11.24633, 49.74745] } },
      { _id: sectorId, parentAreaId: areaId, name: "Main sector", type: "sector", location: { type: "Point", coordinates: [11.24633, 49.74745] } },
    ],
    routes: [{
      _id: new Types.ObjectId().toString(), areaId: sectorId, name: "Sonntagsspaziergang",
      location: { type: "Point", coordinates: [11.24633, 49.74745] },
      discipline: "sport", grade: { system: "uiaa", value: "6+", rank: requiredGradeRank("uiaa", "6+") },
      styles: [], lengthMeters: 20,
    }],
  };
};

describe("climbing sample import", () => {
  it("rejects cyclic and missing parents before writing any catalogue data", async () => {
    const data = sample();
    const [crag, sector] = data.areas;
    if (!crag || !sector) throw new Error("Missing sample hierarchy");
    crag.parentAreaId = sector._id;
    await expect(importConnectedDataset(data)).rejects.toThrow("Area hierarchy cycle");
    crag.parentAreaId = new Types.ObjectId().toString();
    await expect(importConnectedDataset(data)).rejects.toThrow("Missing parent");
    expect(await AreaModel.countDocuments()).toBe(0);
    expect(await RouteModel.countDocuments()).toBe(0);
  });

  it("rejects a roped grade on a bouldering problem", async () => {
    const data = sample();
    const [route] = data.routes;
    if (!route) throw new Error("Missing sample route");
    route.discipline = "bouldering";
    await expect(validateDataset(data)).rejects.toThrow("Grade system conflicts with discipline");
  });

  it("reuses seed IDs and region parents, preserves known styles and can run twice", async () => {
    const location: Dataset["areas"][number]["location"] = { type: "Point", coordinates: [11.24633, 49.74745] };
    const region = await AreaModel.create({ name: "Frankenjura", type: "region", location });
    const crag = await AreaModel.create({ name: "Röthelfels", type: "climbingArea", parentAreaId: region._id, location });
    const sector = await AreaModel.create({ name: "Main sector", type: "sector", parentAreaId: crag._id, location });
    const data = sample();
    const existing = await RouteModel.create({ ...data.routes[0], _id: new Types.ObjectId(), areaId: sector._id, styles: ["vertical"] });
    const first = await importConnectedDataset(data);
    const second = await importConnectedDataset(data);
    expect(first).toEqual(second);
    expect(first.areaIds[data.areas[0]!._id]).toBe(crag._id.toString());
    expect(first.routeIds[data.routes[0]!._id]).toBe(existing._id.toString());
    expect(await AreaModel.countDocuments()).toBe(3);
    expect(await RouteModel.countDocuments()).toBe(1);
    expect((await AreaModel.findById(crag._id))?.parentAreaId?.toString()).toBe(region._id.toString());
    expect((await RouteModel.findById(existing._id))?.styles).toEqual(["vertical"]);
  });

  it("saves a topo with its route number and exposes it through the route API", async () => {
    const data = sample();
    const enriched = attachTopoMedia(data, {
      formatVersion: 1,
      topos: [{ id: "topo-one", url: "https://res.cloudinary.com/demo/image/upload/topo.png", cloudinaryPublicId: "kraxler/topos/topo-one", pixelWidth: 427, pixelHeight: 320, routeNumberMappings: [{ routeId: data.routes[0]!._id, number: "15" }] }],
    });
    const result = await importConnectedDataset(enriched);
    const response = await request(app).get(`/api/v1/routes/${result.routeIds[data.routes[0]!._id]}`);
    expect(response.status).toBe(200);
    expect(response.body.data.topos).toEqual(enriched.routes[0]!.topos);
    expect(response.body.data.topos[0]).not.toHaveProperty("_id");
  });

  it("rejects dangling topo associations and unsafe URLs before importing", async () => {
    const data = sample();
    expect(() => attachTopoMedia(data, { formatVersion: 1, topos: [{ id: "bad", url: null, pixelWidth: 10, pixelHeight: 10, routeNumberMappings: [{ routeId: new Types.ObjectId().toString(), number: "1" }] }] })).toThrow("unknown route");
    data.routes[0]!.topos = [{ id: "bad", imageUrl: "javascript:alert(1)", routeNumber: "1", pixelWidth: 10, pixelHeight: 10 }];
    await expect(validateDataset(data)).rejects.toThrow("HTTPS URL");
  });
});

describe("GET /api/v1/map-routes", () => {
  it("uses the parent crag and returns only filter and marker data", async () => {
    const data = sample();
    const route = data.routes[0]!;
    route.description = "Only needed on the detail page";
    route.topos = [{
      id: "image", imageUrl: "https://example.com/image.jpg", pixelWidth: 50, pixelHeight: 50, routeNumber: "1",
    }];
    await importConnectedDataset(data);
    const response = await request(app).get("/api/v1/map-routes?bbox=11,49,12,50").expect(200);
    expect(response.body.data).toHaveLength(1);
    expect(response.body.data[0]).toMatchObject({
      climbingAreaId: data.areas[0]!._id,
      route: { id: route._id, areaId: route.areaId, locationPrecision: "sector", lengthMeters: 20 },
    });
    expect(response.body.data[0].route).not.toHaveProperty("topos");
    expect(response.body.data[0].route).not.toHaveProperty("description");
    const empty = await request(app).get("/api/v1/map-routes?bbox=5,1,6,2").expect(200);
    expect(empty.body.data).toEqual([]);
    await request(app).get("/api/v1/map-routes?bbox=bad").expect(400);
  });

  it("retains explicit accuracy even outside the area bounds and clears it on approximate reimport", async () => {
    const data = sample();
    const route = data.routes[0]!;
    route.location = { type: "Point", coordinates: [11.252, 49.747] };
    route.locationPrecision = "route";
    await importConnectedDataset(data);
    for (const bbox of ["11.25,49.74,11.26,49.75", "11.24,49.74,11.248,49.75", "-180,-90,180,90"]) {
      const result = await request(app).get("/api/v1/map-routes").query({ bbox }).expect(200);
      expect(result.body.data).toHaveLength(1);
      expect(result.body.data[0].route.locationPrecision).toBe("route");
    }
    delete route.locationPrecision;
    route.location = data.areas[1]!.location;
    await importConnectedDataset(data);
    const result = await request(app).get(`/api/v1/routes/${route._id}`).expect(200);
    expect(result.body.data.locationPrecision).toBe("sector");
  });
});
