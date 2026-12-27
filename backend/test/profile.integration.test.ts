import { MongoMemoryServer } from "mongodb-memory-server-core";
import request from "supertest";
import { afterAll, afterEach, beforeAll, beforeEach, describe, expect, it, vi } from "vitest";

import { createApp } from "../src/app.js";
import { InvalidAuthTokenError } from "../src/auth/auth-token.js";
import { connectToDatabase, disconnectFromDatabase } from "../src/database/mongo.js";
import { UserProfileModel } from "../src/modules/profile/profile.model.js";
import { AccountActivity, withPrivateWrite } from "../src/modules/deletion/account-deletion.js";
import { PersonalRouteModel } from "../src/modules/personal-routes/personal-route.model.js";
import { ApiError } from "../src/errors/api-error.js";

const uploadedPhoto = {
  url: "https://res.cloudinary.com/kraxler/image/upload/v1/kraxler/test/avatars/photo.jpg",
  publicId: "kraxler/test/avatars/photo",
};
const avatars = { upload: vi.fn(), remove: vi.fn() };

const identity = { available: vi.fn(), remove: vi.fn() };
const app = createApp({ verifyAuthToken: async (token, checkRevoked) => {
  if (token === "stale" || token === "google" || token === "apple") {
    expect(checkRevoked).toBe(true);
    const provider = token === "stale" ? "password" : token + ".com";
    return { userId: "alice", authTime: 1, provider };
  }
  if (token === "missing") return { userId: "alice" };
  if (token === "alice" || token === "bob") {
    return { userId: token, provider: "password", authTime: checkRevoked ? Math.floor(Date.now() / 1000) : 0 };
  }
  throw new InvalidAuthTokenError();
}, avatarStorage: avatars, identityDeletion: identity });
let database: MongoMemoryServer;
const profile = { displayName: "Tobias", avatarBase64: null, usesDefaultAvatar: false };
const jpeg = Buffer.from([0xff, 0xd8, 0xff, 0xd9]).toString("base64");
beforeEach(() => {
  identity.available.mockReset().mockResolvedValue(true);
  identity.remove.mockReset().mockResolvedValue(undefined);
  avatars.upload.mockReset().mockResolvedValue(uploadedPhoto);
  avatars.remove.mockReset().mockResolvedValue(undefined);
});

beforeAll(async () => {
  database = await MongoMemoryServer.create({ binary: { version: "8.2.6" } });
  await connectToDatabase(database.getUri());
  await UserProfileModel.syncIndexes();
});
afterEach(async () => {
  await AccountActivity.deleteMany({});
  await UserProfileModel.deleteMany({});
  await PersonalRouteModel.deleteMany({});
});
afterAll(async () => { await disconnectFromDatabase(); await database.stop(); });

describe("user profiles", () => {
  it("requires authentication", async () => {
    expect((await request(app).get("/api/v1/me/profile")).status).toBe(401);
    expect((await request(app).put("/api/v1/me/profile").send(profile)).status).toBe(401);
  });

  it("falls back to the identity-provider profile before an override is saved", async () => {
    const response = await request(app).get("/api/v1/me/profile").auth("alice", { type: "bearer" });
    expect(response.body.data).toEqual({ displayName: null, avatarBase64: null, avatarUrl: null, usesDefaultAvatar: false });
  });

  it("saves the name and avatar preference and isolates each account", async () => {
    const updated = await request(app).put("/api/v1/me/profile").auth("alice", { type: "bearer" })
      .send({ ...profile, displayName: "  Tobias  ", usesDefaultAvatar: true });
    expect(updated.status).toBe(200);
    expect(updated.body.data).toEqual({ ...profile, avatarUrl: null, usesDefaultAvatar: true });
    const alice = await request(app).get("/api/v1/me/profile").auth("alice", { type: "bearer" });
    const bob = await request(app).get("/api/v1/me/profile").auth("bob", { type: "bearer" });
    expect(alice.body.data.displayName).toBe("Tobias");
    expect(bob.body.data.displayName).toBeNull();
    expect(alice.body.data.userId).toBeUndefined();
  });

  it.each([
    { ...profile, displayName: " " },
    { ...profile, displayName: "x".repeat(81) },
    { ...profile, email: "changed@example.com" },
    { ...profile, userId: "bob" },
    { ...profile, avatarUrl: "https://example.com/avatar.jpg" },
    { ...profile, avatarPublicId: "another-user/photo" },
    { ...profile, avatarBase64: "<svg>not an image</svg>" },
    { ...profile, avatarBase64: Buffer.alloc(49_153).toString("base64") },
  ])("rejects invalid or unsupported profile updates", async (body) => {
    const response = await request(app).put("/api/v1/me/profile")
      .auth("alice", { type: "bearer" }).send(body);
    expect(response.status).toBe(400);
    expect(await UserProfileModel.countDocuments()).toBe(0);
  });

  it("uploads custom photos to Cloudinary and stores only their references", async () => {
    const response = await request(app).put("/api/v1/me/profile").auth("alice", { type: "bearer" })
      .send({ ...profile, avatarBase64: jpeg });
    expect(response.status).toBe(200);
    expect(avatars.upload).toHaveBeenCalledWith(Buffer.from(jpeg, "base64"));
    expect(response.body.data.avatarUrl).toBe(uploadedPhoto.url);
    expect(response.body.data.avatarBase64).toBeNull();
    expect(response.body.data.avatarPublicId).toBeUndefined();
    const stored = await UserProfileModel.findOne({ userId: "alice" }).lean();
    expect(stored?.avatarUrl).toBe(uploadedPhoto.url);
    expect(stored?.avatarPublicId).toBe(uploadedPhoto.publicId);
    expect(stored?.avatarBase64).toBeNull();
    const bob = await request(app).get("/api/v1/me/profile").auth("bob", { type: "bearer" });
    expect(bob.body.data.avatarUrl).toBeNull();
  });

  it("keeps the existing Cloudinary photo when only the name changes", async () => {
    await UserProfileModel.create({ userId: "alice", ...profile, avatarUrl: uploadedPhoto.url, avatarPublicId: uploadedPhoto.publicId });
    const response = await request(app).put("/api/v1/me/profile").auth("alice", { type: "bearer" })
      .send({ ...profile, displayName: "Alice" });
    expect(response.status).toBe(200);
    expect(response.body.data.avatarUrl).toBe(uploadedPhoto.url);
    expect(avatars.upload).not.toHaveBeenCalled();
    expect(avatars.remove).not.toHaveBeenCalled();
  });

  it("replaces photos and deletes the previous Cloudinary asset", async () => {
    await UserProfileModel.create({ userId: "alice", ...profile, avatarUrl: "https://res.cloudinary.com/kraxler/old.jpg", avatarPublicId: "kraxler/test/avatars/old" });
    const response = await request(app).put("/api/v1/me/profile").auth("alice", { type: "bearer" })
      .send({ ...profile, avatarBase64: jpeg });
    expect(response.status).toBe(200);
    expect(response.body.data.avatarUrl).toBe(uploadedPhoto.url);
    expect(avatars.remove).toHaveBeenCalledExactlyOnceWith("kraxler/test/avatars/old");
  });

  it("removes the Cloudinary photo when the default avatar is selected", async () => {
    await UserProfileModel.create({ userId: "alice", ...profile, avatarUrl: uploadedPhoto.url, avatarPublicId: uploadedPhoto.publicId });
    const response = await request(app).put("/api/v1/me/profile").auth("alice", { type: "bearer" })
      .send({ ...profile, usesDefaultAvatar: true });
    expect(response.status).toBe(200);
    expect(response.body.data).toEqual({ ...profile, avatarUrl: null, usesDefaultAvatar: true });
    expect((await UserProfileModel.findOne({ userId: "alice" }).lean())?.avatarPublicId).toBeNull();
    expect(avatars.remove).toHaveBeenCalledExactlyOnceWith(uploadedPhoto.publicId);
  });

  it("keeps the current photo and name if an upload fails", async () => {
    await UserProfileModel.create({ userId: "alice", ...profile, avatarUrl: uploadedPhoto.url, avatarPublicId: uploadedPhoto.publicId });
    avatars.upload.mockRejectedValueOnce(new ApiError(503, "avatar_storage_unavailable", "Couldn’t save photo. Try again."));
    const response = await request(app).put("/api/v1/me/profile").auth("alice", { type: "bearer" })
      .send({ ...profile, displayName: "Changed", avatarBase64: jpeg });
    expect(response.status).toBe(503);
    const stored = await UserProfileModel.findOne({ userId: "alice" }).lean();
    expect(stored?.displayName).toBe("Tobias");
    expect(stored?.avatarUrl).toBe(uploadedPhoto.url);
    expect(avatars.remove).not.toHaveBeenCalled();
  });

  it("cleans up an uploaded image if the database write fails", async () => {
    const write = vi.spyOn(UserProfileModel, "findOneAndUpdate").mockImplementationOnce(() => { throw new Error("Database unavailable"); });
    try {
      const response = await request(app).put("/api/v1/me/profile").auth("alice", { type: "bearer" })
        .send({ ...profile, avatarBase64: jpeg });
      expect(response.status).toBe(500);
      expect(avatars.remove).toHaveBeenCalledExactlyOnceWith(uploadedPhoto.publicId);
      expect(await UserProfileModel.countDocuments()).toBe(0);
    } finally { write.mockRestore(); }
  });

  it("keeps legacy photos readable and migrates them when saved", async () => {
    await UserProfileModel.create({ userId: "alice", ...profile, avatarBase64: jpeg });
    const before = await request(app).get("/api/v1/me/profile").auth("alice", { type: "bearer" });
    expect(before.body.data.avatarBase64).toBe(jpeg);
    const migrated = await request(app).put("/api/v1/me/profile").auth("alice", { type: "bearer" })
      .send({ ...profile, avatarBase64: jpeg });
    expect(migrated.status).toBe(200);
    expect(migrated.body.data.avatarBase64).toBeNull();
    expect(migrated.body.data.avatarUrl).toBe(uploadedPhoto.url);
  });

  it("rejects a concurrent replacement and cleans up its unused upload", async () => {
    await UserProfileModel.create({ userId: "alice", ...profile });
    let release: () => void = () => {};
    const bothUploaded = new Promise<void>((resolve) => { release = resolve; });
    let count = 0;
    avatars.upload.mockImplementation(async () => {
      const id = ++count;
      if (count === 2) release();
      await bothUploaded;
      return { url: `${uploadedPhoto.url}?test=${id}`, publicId: `photo-${id}` };
    });
    const results = await Promise.all(["First", "Second"].map((displayName) => request(app)
      .put("/api/v1/me/profile").auth("alice", { type: "bearer" }).send({ ...profile, displayName, avatarBase64: jpeg })));
    expect(results.map((result) => result.status).sort()).toEqual([200, 409]);
    const stored = await UserProfileModel.findOne({ userId: "alice" }).lean();
    expect(avatars.remove).toHaveBeenCalledTimes(1);
    expect(avatars.remove.mock.calls[0]![0]).not.toBe(stored?.avatarPublicId);
  });
});

describe("onboarding and climbing preferences", () => {
  const path = "/api/v1/me/profile/preferences";
  const save = (body: object) => request(app).put(path).auth("alice", { type: "bearer" }).send(body);
  const read = (owner = "alice") => request(app).get("/api/v1/me/profile").auth(owner, { type: "bearer" });
  const sport = { discipline: "sport", scale: "french", minimum: "6a", maximum: "7b" };

  it("authenticates writes and keeps a skipped setup unrestricted and private", async () => {
    const skipped = { styles: [], onboarding: "skipped" };
    expect((await request(app).put(path).send(skipped)).status).toBe(401);
    expect((await save(skipped)).body.data).toEqual(skipped);
    expect((await read()).body.data).toEqual({ displayName: null, avatarBase64: null,
      avatarUrl: null, usesDefaultAvatar: false, preferences: skipped });
    const bob = await read("bob");
    expect(bob.body.supportsPreferences).toBe(true);
    expect(bob.body.data.preferences).toBeUndefined();
    expect((await save({ styles: [sport] })).body.data).toEqual({ styles: [sport], onboarding: "skipped" });
  });

  it("retains styles during profile edits and does not touch photos on preference changes", async () => {
    const preferences = { onboarding: "completed", styles: [
      sport, { discipline: "trad", scale: "uiaa" }, { discipline: "bouldering", scale: "vScale", maximum: "V9" },
    ] };
    expect((await save(preferences)).body.data).toEqual(preferences);
    const edit = await request(app).put("/api/v1/me/profile").auth("alice", { type: "bearer" })
      .send({ ...profile, avatarBase64: jpeg });
    expect(edit.body.data.preferences).toEqual(preferences);
    const styles = [{ discipline: "bouldering", scale: "fontainebleau", minimum: "6A" }];
    expect((await save({ styles })).status).toBe(200);
    expect((await read()).body.data).toEqual({ ...profile, avatarUrl: uploadedPhoto.url,
      preferences: { styles, onboarding: "completed" } });
    expect(avatars.upload).toHaveBeenCalledTimes(1);
    expect(avatars.remove).not.toHaveBeenCalled();
  });

  it.each([
    { styles: [sport, sport] },
    { styles: [{ ...sport, minimum: "8a" }] },
    { styles: [{ discipline: "bouldering", scale: "uiaa" }] },
    { styles: [{ ...sport, maximum: "invalid" }] },
    { styles: [{ ...sport, unknown: true }] },
    { styles: [], userId: "bob" },
    { styles: [], onboarding: "pending" },
    { styles: [], avatarUrl: "https://example.test/other.jpg" },
  ])("rejects malformed or out-of-scope settings", async (body) => {
    expect((await save(body)).status).toBe(400);
    expect(await UserProfileModel.countDocuments()).toBe(0);
  });
});

describe("account erasure", () => {
  const path = "/api/v1/me/account-data";
  const erase = (token = "alice", data: object = { confirm: true }) =>
    request(app).delete(path).auth(token, { type: "bearer" }).send(data);

  const remove = (token: string, stage: "data" | "identity", body: object = { confirm: true }) =>
    request(app).delete("/api/v1/me/account" + (stage === "data" ? "/data" : ""))
      .auth(token, { type: "bearer" }).send(body);

  it("can check deployment readiness without changing accounts or trusting a cached grant", async () => {
    await request(app).get("/ready/account-deletion").expect(200, { status: "ready" });
    await request(app).get("/ready/account-deletion").expect(200);
    expect(identity.available).toHaveBeenCalledTimes(1);
    identity.available.mockResolvedValueOnce(false);
    await remove("stale", "data").expect(412);
    expect(await AccountActivity.countDocuments()).toBe(0);
    expect(identity.remove).not.toHaveBeenCalled();
  });

  it.each(["stale", "google"])("accepts a valid older %s session and deletes only its owner", async token => {
    await UserProfileModel.create([{ userId: "alice", ...profile }, { userId: "bob", ...profile }]);
    await remove(token, "identity").expect(409);
    await remove(token, "data").expect(200, { data: { erased: true } });
    expect(identity.remove).not.toHaveBeenCalled();
    await remove("bob", "identity").expect(409);
    await remove("revoked", "identity").expect(401);
    await remove(token, "identity", { confirm: true, uid: "bob" }).expect(400);
    expect(identity.remove).not.toHaveBeenCalled();
    await remove(token, "identity").expect(200, { data: { identityDeleted: true } });
    expect(identity.remove).toHaveBeenCalledExactlyOnceWith("alice");
    expect(await UserProfileModel.distinct("userId")).toEqual(["bob"]);
  });

  it("fails closed before cleanup if permission is missing or cannot be checked", async () => {
    await UserProfileModel.create({ userId: "alice", ...profile, avatarPublicId: uploadedPhoto.publicId });
    identity.available.mockResolvedValueOnce(false).mockRejectedValueOnce(new Error("offline"));
    await remove("stale", "data").expect(412);
    await remove("stale", "data").expect(412);
    expect(await AccountActivity.countDocuments()).toBe(0);
    expect(await UserProfileModel.countDocuments()).toBe(1);
    expect(avatars.remove).not.toHaveBeenCalled();
    expect(identity.remove).not.toHaveBeenCalled();
  });

  it("rejects invalid sessions, provider bypass, missing confirmation and a supplied target", async () => {
    for (const stage of ["data", "identity"] as const) {
      await remove("revoked", stage).expect(401);
      await remove("missing", stage).expect(401);
      await remove("apple", stage).expect(403);
      await remove("stale", stage, { confirm: false }).expect(400);
      await remove("stale", stage, { confirm: true, userId: "bob" }).expect(400);
    }
    expect(identity.available).not.toHaveBeenCalled();
    expect(identity.remove).not.toHaveBeenCalled();
  });

  it("never deletes the identity after failed cleanup and supports retrying a failed Firebase call", async () => {
    await UserProfileModel.create({ userId: "alice", ...profile, avatarPublicId: uploadedPhoto.publicId });
    avatars.remove.mockRejectedValueOnce(new Error("offline"));
    await remove("stale", "data").expect(500);
    await remove("stale", "identity").expect(409);
    expect(identity.remove).not.toHaveBeenCalled();
    await remove("stale", "data").expect(200);
    identity.remove.mockRejectedValueOnce(new Error("offline"));
    await remove("stale", "identity").expect(503);
    await remove("stale", "data").expect(200);
    await remove("stale", "identity").expect(200);
    expect(identity.remove).toHaveBeenCalledTimes(2);
  });

  it("requires a fresh, revocation-checked identity, explicit consent and no target ID", async () => {
    await UserProfileModel.create({ userId: "alice", ...profile });
    await request(app).delete(path).send({ confirm: true }).expect(401);
    await erase("stale").expect(401);
    await erase("missing").expect(401);
    await erase("alice", { confirm: false }).expect(400);
    await erase("bob", { confirm: true, userId: "alice" }).expect(400);
    expect(await UserProfileModel.countDocuments()).toBe(1);
    expect(await AccountActivity.countDocuments()).toBe(0);
  });

  it("keeps the photo reference on failure, retries and blocks old offline changes", async () => {
    await UserProfileModel.create({ userId: "alice", ...profile, avatarPublicId: uploadedPhoto.publicId });
    await UserProfileModel.create({ userId: "bob", ...profile });
    avatars.remove.mockRejectedValueOnce(new ApiError(503, "avatar_storage_unavailable", "Try again."));
    await erase().expect(503);
    expect((await UserProfileModel.findOne({ userId: "alice" }))?.avatarPublicId).toBe(uploadedPhoto.publicId);
    await erase().expect(200, { data: { erased: true } });
    await erase().expect(200);
    expect(avatars.remove).toHaveBeenCalledTimes(2);
    await request(app).put("/api/v1/me/profile").auth("alice", { type: "bearer" }).send(profile).expect(409);
    await request(app).put("/api/v1/me/profile/preferences").auth("alice", { type: "bearer" })
      .send({ styles: [] }).expect(409);
    expect(await UserProfileModel.findOne({ userId: "alice" })).toBeNull();
    expect((await UserProfileModel.findOne({ userId: "bob" }))?.displayName).toBe(profile.displayName);
  });

  it("refuses to finish while a private write is still in flight", async () => {
    await withPrivateWrite("alice", async () => {
      await erase().expect(409);
      await UserProfileModel.create({ userId: "alice", ...profile });
    });
    await erase().expect(200);
    expect(await UserProfileModel.countDocuments()).toBe(0);
  });
});
