import { Types } from "mongoose";
import request from "supertest";
import {
  afterEach,
  beforeEach,
  describe,
  expect,
  it,
  vi,
} from "vitest";

import {
  InvalidAuthTokenError,
  type AuthTokenVerifier,
} from "../src/auth/auth-token.js";
import { createApp } from "../src/app.js";
import { useTestDatabase } from "./support/database.js";
import { AreaModel } from "../src/modules/areas/area.model.js";
import { AccountActivity } from "../src/modules/deletion/account-deletion.js";
import { PersonalRouteModel } from "../src/modules/personal-routes/personal-route.model.js";
import { requiredGradeRank } from "./support/grade.js";
import { RouteModel } from "../src/modules/routes/route.model.js";

let routeId: Types.ObjectId;
let climbingAreaId: Types.ObjectId;

const verifyAuthToken: AuthTokenVerifier = async (token) => {
  if (token === "alice-token") {
    return { userId: "alice", provider: "password", authTime: Math.floor(Date.now() / 1000) };
  }

  if (token === "bob-token") {
    return { userId: "bob" };
  }

  throw new InvalidAuthTokenError();
};

const app = createApp({
  verifyAuthToken,
  identityDeletion: { available: async () => true, isAbsent: async () => false, remove: async () => {} },
});

const authenticated = (method: "get" | "put", path: string, token = "alice-token") =>
  request(app)[method](path).set("Authorization", `Bearer ${token}`);

useTestDatabase(AreaModel, RouteModel, PersonalRouteModel);

beforeEach(async () => {
  const fontainebleau = await AreaModel.create({
    name: "Fontainebleau",
    type: "region",
    location: { type: "Point", coordinates: [2.63823, 48.44704] },
  });
  const cuvier = await AreaModel.create({
    name: "Cuvier",
    type: "climbingArea",
    parentAreaId: fontainebleau._id,
    location: { type: "Point", coordinates: [2.63823, 48.44704] },
  });
  const area = await AreaModel.create({
    name: "Bas Cuvier",
    type: "sector",
    parentAreaId: cuvier._id,
    location: { type: "Point", coordinates: [2.63823, 48.44704] },
  });
  const route = await RouteModel.create({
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

  routeId = route._id;
  climbingAreaId = cuvier._id;
});

afterEach(async () => {
  await Promise.all([
    AccountActivity.deleteMany({}),
    PersonalRouteModel.deleteMany({}),
    RouteModel.deleteMany({}),
    AreaModel.deleteMany({}),
  ]);
});

describe("personal routes authentication", () => {
  it("requires a bearer token", async () => {
    const response = await request(app).get("/api/v1/me/routes");

    expect(response.status).toBe(401);
    expect(response.body.error.code).toBe("authentication_required");
  });

  it("rejects invalid tokens", async () => {
    const response = await authenticated(
      "get",
      "/api/v1/me/routes",
      "invalid-token",
    );

    expect(response.status).toBe(401);
    expect(response.body.error.code).toBe("invalid_authentication_token");
  });
});

describe("PUT /api/v1/me/routes/:routeId", () => {
  it("stores saved and ticked independently while retaining the tick date", async () => {
    const firstResponse = await authenticated(
      "put",
      `/api/v1/me/routes/${routeId.toString()}`,
    ).send({ isSaved: false, isTicked: true });

    expect(firstResponse.status).toBe(200);
    expect(firstResponse.body.data).toEqual({
      routeId: routeId.toString(),
      isSaved: false,
      isTicked: true,
      tickedAt: expect.any(String),
    });

    const secondResponse = await authenticated(
      "put",
      `/api/v1/me/routes/${routeId.toString()}`,
    ).send({ isSaved: true, isTicked: true });

    expect(secondResponse.status).toBe(200);
    expect(secondResponse.body.data.tickedAt).toBe(
      firstResponse.body.data.tickedAt,
    );
  });

  it("keeps the first tick date across simultaneous requests and retries", async () => {
    const path = "/api/v1/me/routes/" + routeId.toString();
    const tick = () => authenticated("put", path).send({ isSaved: false, isTicked: true }).expect(200);
    const replies = await Promise.all([tick(), tick(), tick(), tick()]);
    const records = await PersonalRouteModel.find({ userId: "alice", routeId }).lean();
    expect(records).toHaveLength(1);
    const timestamp = records[0]?.tickedAt?.toISOString();
    expect(timestamp).toBeDefined();
    for (const reply of replies) expect(reply.body.data.tickedAt).toBe(timestamp);
    expect((await tick()).body.data.tickedAt).toBe(timestamp);
  });

  it("keeps a saved route when deletion begins after the initial access check", async () => {
    await PersonalRouteModel.create({ userId: "alice", routeId, isSaved: true });
    const lookup = RouteModel.exists({ _id: routeId });
    lookup.pre(async () => {
      await request(app).delete("/api/v1/me/account/data").auth("alice-token", { type: "bearer" })
        .send({ confirm: true }).expect(200);
    });
    const exists = vi.spyOn(RouteModel, "exists").mockReturnValueOnce(lookup);
    try {
      const result = await authenticated("put", "/api/v1/me/routes/" + routeId.toString())
        .send({ isSaved: false, isTicked: false });
      expect(result.status).toBe(409);
      expect(result.body.error.code).toBe("account_deletion_pending");
      expect(await PersonalRouteModel.exists({ userId: "alice", routeId, isSaved: true })).toBeTruthy();
    } finally {
      exists.mockRestore();
    }
  });

  it("removes an empty personal route record", async () => {
    await authenticated(
      "put",
      `/api/v1/me/routes/${routeId.toString()}`,
    ).send({ isSaved: true, isTicked: false });

    const response = await authenticated(
      "put",
      `/api/v1/me/routes/${routeId.toString()}`,
    ).send({ isSaved: false, isTicked: false });

    expect(response.status).toBe(200);
    expect(await PersonalRouteModel.countDocuments()).toBe(0);
  });

  it("rejects incomplete state and missing routes", async () => {
    const invalidStateResponse = await authenticated(
      "put",
      `/api/v1/me/routes/${routeId.toString()}`,
    ).send({ isSaved: true });
    const missingRouteResponse = await authenticated(
      "put",
      `/api/v1/me/routes/${new Types.ObjectId().toString()}`,
    ).send({ isSaved: true, isTicked: false });

    expect(invalidStateResponse.status).toBe(400);
    expect(invalidStateResponse.body.error.code).toBe(
      "invalid_personal_route_state",
    );
    expect(missingRouteResponse.status).toBe(404);
  });
});

describe("GET /api/v1/me/routes", () => {
  it("lists the current user's routes with their climbing details", async () => {
    await authenticated(
      "put",
      `/api/v1/me/routes/${routeId.toString()}`,
    ).send({ isSaved: true, isTicked: true });

    const response = await authenticated("get", "/api/v1/me/routes");

    expect(response.status).toBe(200);
    expect(response.body.meta).toEqual({ count: 1 });
    expect(response.body.data[0]).toEqual({
      route: expect.objectContaining({
        id: routeId.toString(),
        name: "La Marie Rose",
      }),
      areaName: "Cuvier",
      climbingAreaId: climbingAreaId.toString(),
      routeId: routeId.toString(),
      isSaved: true,
      isTicked: true,
      tickedAt: expect.any(String),
    });
  });

  it("keeps each user's library private", async () => {
    await authenticated(
      "put",
      `/api/v1/me/routes/${routeId.toString()}`,
    ).send({ isSaved: true, isTicked: false });

    const response = await authenticated(
      "get",
      "/api/v1/me/routes",
      "bob-token",
    );

    expect(response.status).toBe(200);
    expect(response.body.data).toEqual([]);
  });
});

describe("GET /api/v1/me/routes/:routeId", () => {
  it("returns a default state when the user has not saved or ticked a route", async () => {
    const response = await authenticated(
      "get",
      `/api/v1/me/routes/${routeId.toString()}`,
    );

    expect(response.status).toBe(200);
    expect(response.body.data).toEqual({
      routeId: routeId.toString(),
      isSaved: false,
      isTicked: false,
    });
  });
});

describe("library climbing-area identity", () => {
  it.each([[true, false], [false, true], [true, true]])(
    "restores saved=%s, ticked=%s when the imported climbing area has a null parent",
    async (isSaved, isTicked) => {
      await AreaModel.updateOne({ _id: climbingAreaId }, { $set: { parentAreaId: null } });
      const path = "/api/v1/me/routes";
      await authenticated("put", `${path}/${routeId}`).send({ isSaved, isTicked }).expect(200);
      await authenticated("get", `${path}/${routeId}`).expect(200);

      const response = await authenticated("get", path).expect(200);
      expect(response.headers["cache-control"]).toContain("no-store");
      expect(response.body.data).toMatchObject([{
        routeId: routeId.toString(),
        areaName: "Cuvier",
        climbingAreaId: climbingAreaId.toString(),
        isSaved,
        isTicked,
      }]);
    },
  );

  it("uses one parent ID for routes in different sectors, even with duplicate area names elsewhere", async () => {
    const first = await RouteModel.findById(routeId).lean().exec();
    const secondSector = await AreaModel.create({ name: "Another sector", type: "sector", parentAreaId: climbingAreaId, location: first!.location });
    const sameNameArea = await AreaModel.create({ name: "Cuvier", type: "climbingArea", location: first!.location });
    const otherRoutes = await RouteModel.create([
      { ...first, _id: new Types.ObjectId(), areaId: secondSector._id, name: "Second sector route" },
      { ...first, _id: new Types.ObjectId(), areaId: sameNameArea._id, name: "Different area route" },
    ]);
    await PersonalRouteModel.create([routeId, ...otherRoutes.map((route) => route._id)].map((id) => ({ userId: "alice", routeId: id, isSaved: true })));
    const response = await authenticated("get", "/api/v1/me/routes");
    expect(response.status).toBe(200);
    const entries = response.body.data as { routeId: string; areaName: string; climbingAreaId: string }[];
    expect(entries.every((entry) => entry.areaName === "Cuvier")).toBe(true);
    expect(entries.find((entry) => entry.routeId === routeId.toString())?.climbingAreaId).toBe(climbingAreaId.toString());
    expect(entries.find((entry) => entry.routeId === otherRoutes[0]!._id.toString())?.climbingAreaId).toBe(climbingAreaId.toString());
    expect(entries.find((entry) => entry.routeId === otherRoutes[1]!._id.toString())?.climbingAreaId).toBe(sameNameArea._id.toString());
  });
});

it("clears only the caller's activity and protects public areas, routes and topos", async () => {
  const path = "/api/v1/me/routes/" + routeId.toString();
  const state = { isSaved: true, isTicked: true };
  const topos = [{ id: "shared", imageUrl: "https://example.test/route.jpg" }];
  await RouteModel.updateOne({ _id: routeId }, { $set: { topos } });
  await authenticated("put", path).send(state).expect(200);
  await authenticated("put", path, "bob-token").send(state).expect(200);
  await request(app).post("/api/v1/me/account/prepare").auth("alice-token", { type: "bearer" })
    .send({ confirm: true }).expect(200);
  expect(await PersonalRouteModel.countDocuments({ userId: "alice" })).toBe(1);
  await request(app).delete("/api/v1/me/account").auth("alice-token", { type: "bearer" })
    .send({ confirm: true }).expect(200);
  await authenticated("put", path).send(state).expect(409);
  expect(await PersonalRouteModel.countDocuments({ userId: "alice" })).toBe(0);
  expect(await PersonalRouteModel.countDocuments({ userId: "bob" })).toBe(1);
  expect(await AreaModel.countDocuments()).toBe(3);
  expect((await RouteModel.findById(routeId).lean())?.topos).toMatchObject(topos);
});
