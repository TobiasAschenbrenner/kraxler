import request from "supertest";
import { afterEach, describe, expect, it } from "vitest";

import { app } from "../src/app.js";
import { useTestDatabase } from "./support/database.js";
import { AreaModel } from "../src/modules/areas/area.model.js";
import { requiredGradeRank } from "./support/grade.js";
import { RouteModel } from "../src/modules/routes/route.model.js";

useTestDatabase(AreaModel, RouteModel);

afterEach(async () => {
  await Promise.all([RouteModel.deleteMany({}), AreaModel.deleteMany({})]);
});

describe("GET /api/v1/search", () => {
  it("finds areas and routes by name without matching case", async () => {
    const area = await AreaModel.create({
      name: "Cuvier",
      type: "climbingArea",
      location: { type: "Point", coordinates: [2.63823, 48.44704] },
    });

    await RouteModel.create({
      name: "La Marie Rose",
      areaId: area._id,
      location: { type: "Point", coordinates: [2.63823, 48.44704] },
      discipline: "bouldering",
      grade: {
        system: "fontainebleau",
        value: "6A",
        rank: requiredGradeRank("fontainebleau", "6A"),
      },
      styles: ["overhang"],
    });

    const response = await request(app).get("/api/v1/search").query({ q: "iE" });

    expect(response.status).toBe(200);
    expect(response.body.data.areas).toEqual([
      expect.objectContaining({ name: "Cuvier", type: "climbingArea" }),
    ]);
    expect(response.body.data.routes).toEqual([
      expect.objectContaining({
        name: "La Marie Rose",
        areaId: area._id.toString(),
      }),
    ]);
    expect(response.body.meta).toEqual({ areaCount: 1, routeCount: 1 });
  });

  it("treats regular-expression characters as ordinary search text", async () => {
    await AreaModel.create({
      name: "Sector A+",
      type: "sector",
      location: { type: "Point", coordinates: [11.2, 49.7] },
    });
    await AreaModel.create({
      name: "Sector AAA",
      type: "sector",
      location: { type: "Point", coordinates: [11.3, 49.8] },
    });

    const response = await request(app).get("/api/v1/search").query({ q: "A+" });

    expect(response.status).toBe(200);
    expect(
      response.body.data.areas.map((area: { name: string }) => area.name),
    ).toEqual(["Sector A+"]);
  });

  it("rejects search terms shorter than two characters", async () => {
    const response = await request(app).get("/api/v1/search").query({ q: "a" });

    expect(response.status).toBe(400);
    expect(response.body.error.code).toBe("invalid_search_query");
  });
});
