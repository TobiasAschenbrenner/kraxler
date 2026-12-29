import request from "supertest";
import { afterEach, describe, expect, it } from "vitest";

import { app } from "../src/app.js";
import { useTestDatabase } from "./support/database.js";
import { AreaModel } from "../src/modules/areas/area.model.js";

useTestDatabase(AreaModel);

afterEach(async () => {
  await AreaModel.deleteMany({});
});

describe("GET /api/v1/areas", () => {
  it("returns only areas inside the requested map bounds", async () => {
    await AreaModel.create([
      {
        name: "Frankenjura",
        type: "climbingArea",
        location: { type: "Point", coordinates: [11.35, 49.75] },
      },
      {
        name: "Fontainebleau",
        type: "climbingArea",
        location: { type: "Point", coordinates: [2.66, 48.4] },
      },
      {
        name: "Yosemite Valley",
        type: "climbingArea",
        location: { type: "Point", coordinates: [-119.6, 37.74] },
      },
    ]);

    const response = await request(app)
      .get("/api/v1/areas")
      .query({ bbox: "5,47,15,55" });

    expect(response.status).toBe(200);
    expect(response.body).toEqual({
      data: [
        {
          id: expect.any(String),
          name: "Frankenjura",
          type: "climbingArea",
          location: {
            type: "Point",
            coordinates: [11.35, 49.75],
          },
        },
      ],
      meta: {
        count: 1,
      },
    });
  });

  it("returns an empty list for a viewport without climbing areas", async () => {
    const response = await request(app).get("/api/v1/areas").query({ bbox: "88,1,89,2" });
    expect(response.status).toBe(200);
    expect(response.body).toEqual({ data: [], meta: { count: 0 } });
  });

  it.each(["-180,-90,180,90", "-170,-75,170,75"])(
    "keeps the center of the map in a wide viewport (%s)",
    async (bbox) => {
      await AreaModel.create({
        name: "Cuvier",
        type: "climbingArea",
        location: { type: "Point", coordinates: [2.66, 48.4] },
      });
      const response = await request(app).get("/api/v1/areas").query({ bbox });
      expect(response.status).toBe(200);
      expect(response.body.data).toMatchObject([{ name: "Cuvier" }]);
    },
  );

  it("rejects a missing bounding box", async () => {
    const response = await request(app).get("/api/v1/areas");

    expect(response.status).toBe(400);
    expect(response.body.error.code).toBe("invalid_bounding_box");
  });

  it("rejects an invalid bounding box", async () => {
    const response = await request(app)
      .get("/api/v1/areas")
      .query({ bbox: "15,55,5,47" });

    expect(response.status).toBe(400);
    expect(response.body.error.code).toBe("invalid_bounding_box");
  });
});

describe("GET /ready", () => {
  it("reports the connected database as ready", async () => {
    const response = await request(app).get("/ready");

    expect(response.status).toBe(200);
    expect(response.body).toMatchObject({
      status: "ready",
      dependencies: {
        database: "up",
      },
    });
  });
});
