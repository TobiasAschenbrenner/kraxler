import sharp from "sharp";
import { Types } from "mongoose";
import { MongoMemoryServer } from "mongodb-memory-server-core";
import request from "supertest";
import { afterAll, afterEach, beforeAll, beforeEach, describe, expect, it, vi } from "vitest";

import { createApp } from "../src/app.js";
import { InvalidAuthTokenError } from "../src/auth/auth-token.js";
import { connectToDatabase, disconnectFromDatabase } from "../src/database/mongo.js";
import { UserProfileModel } from "../src/modules/profile/profile.model.js";
import { AccountActivity, reconcileDeletions, withPrivateWrite } from "../src/modules/deletion/account-deletion.js";
import { PersonalRouteModel } from "../src/modules/personal-routes/personal-route.model.js";
import { ApiError } from "../src/errors/api-error.js";
import { createAvatarStorage } from "../src/modules/profile/avatar-storage.js";

const uploadedPhoto = {
  url: "https://res.cloudinary.com/kraxler/image/upload/v1/kraxler/test/avatars/photo.jpg",
  publicId: "kraxler/test/avatars/photo",
};
const download = "https://api.cloudinary.com/v1_1/kraxler/image/download?signature=temporary";
const avatars = { upload: vi.fn(), remove: vi.fn(), downloadUrl: vi.fn() };

const identity = { available: vi.fn(), remove: vi.fn(), isAbsent: vi.fn() };
const makeApp = () => createApp({ verifyAuthToken: async (token, checkRevoked) => {
  if (token === "recent-apple") {
    expect(checkRevoked).toBe(true);
    return { userId: "alice", authTime: Math.floor(Date.now() / 1000), provider: "apple.com" };
  }
  if (token === "stale" || token === "google" || token === "apple") {
    expect(checkRevoked).toBe(true);
    const provider = token === "stale" ? "password" : token + ".com";
    return { userId: "alice", authTime: 1, provider };
  }
  if (token === "cached" && !checkRevoked) return { userId: "alice" };
  if (token === "missing") return { userId: "alice" };
  if (token === "alice" || token === "bob") {
    return { userId: token, provider: "password", authTime: checkRevoked ? Math.floor(Date.now() / 1000) : 0 };
  }
  throw new InvalidAuthTokenError();
}, avatarStorage: avatars, identityDeletion: identity });
let app: ReturnType<typeof makeApp>;
let database: MongoMemoryServer;
const profile = { displayName: "Tobias", avatarBase64: null, usesDefaultAvatar: false };
const jpeg = (await sharp({ create: { width: 256, height: 256, channels: 3, background: "blue" } })
  .jpeg().toBuffer()).toString("base64");
beforeEach(() => {
  app = makeApp();
  identity.isAbsent.mockReset().mockResolvedValue(false);
  identity.available.mockReset().mockResolvedValue(true);
  identity.remove.mockReset().mockResolvedValue(undefined);
  avatars.upload.mockReset().mockResolvedValue({ publicId: uploadedPhoto.publicId });
  avatars.downloadUrl.mockReset().mockReturnValue(download);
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

  it("rejects damaged JPEGs and oversized bodies before upload or storing any changes", async () => {
    const uploadStream = vi.fn();
    const storage = createAvatarStorage({
      cloudName: "test", apiKey: "123", apiSecret: "test-only", avatarFolder: "kraxler/test/avatars",
    }, { uploadStream, remove: vi.fn() });
    const isolated = createApp({ verifyAuthToken: async () => ({ userId: "alice" }), avatarStorage: storage });
    const send = (avatarBase64: string) => request(isolated).put("/api/v1/me/profile")
      .auth("alice", { type: "bearer" }).send({ ...profile, avatarBase64 });
    const damaged = Buffer.from([0xff, 0xd8, 0xff, 0xd9]).toString("base64");
    expect((await send(damaged)).status).toBe(400);
    expect((await send("a".repeat(102_400))).status).toBe(413);
    expect(uploadStream).not.toHaveBeenCalled();
    expect(await UserProfileModel.countDocuments()).toBe(0);
  });

  it("uploads custom photos to Cloudinary and stores only their references", async () => {
    const response = await request(app).put("/api/v1/me/profile").auth("alice", { type: "bearer" })
      .send({ ...profile, avatarBase64: jpeg });
    expect(response.status).toBe(200);
    expect(avatars.upload).toHaveBeenCalledWith(Buffer.from(jpeg, "base64"));
    expect(response.body.data.avatarUrl).toBe(download);
    expect(response.body.data.avatarBase64).toBeNull();
    expect(response.body.data.avatarPublicId).toBeUndefined();
    const stored = await UserProfileModel.findOne({ userId: "alice" }).lean();
    expect(stored?.avatarUrl).toBeNull();
    expect(stored?.avatarPublicId).toBe(uploadedPhoto.publicId);
    expect(stored?.avatarBase64).toBeNull();
    const bob = await request(app).get("/api/v1/me/profile").auth("bob", { type: "bearer" });
    expect(bob.body.data.avatarUrl).toBeNull();
    expect(avatars.downloadUrl).toHaveBeenCalledExactlyOnceWith(uploadedPhoto.publicId);
    avatars.downloadUrl.mockReturnValueOnce(download + "-fresh");
    const read = await request(app).get("/api/v1/me/profile").auth("alice", { type: "bearer" });
    expect(read.body.data.avatarUrl).toBe(download + "-fresh");
    expect(read.headers["cache-control"]).toContain("no-store");
    const edit = await request(app).put("/api/v1/me/profile").auth("alice", { type: "bearer" })
      .send({ ...profile, displayName: "Alex" });
    expect(edit.body.data.avatarUrl).toBe(download);
    expect(avatars.upload).toHaveBeenCalledTimes(1);
  });

  it("throttles repeated photo submissions per account without blocking edits or removal", async () => {
    const send = (uid: string, photo: string | null) => request(app).put("/api/v1/me/profile")
      .auth(uid, { type: "bearer" }).send({ ...profile, avatarBase64: photo, usesDefaultAvatar: !photo });
    for (let count = 0; count < 6; count++) expect((await send("alice", jpeg)).status).toBe(200);
    expect((await send("alice", jpeg)).status).toBe(429);
    expect(avatars.upload).toHaveBeenCalledTimes(6);
    expect((await send("alice", null)).status).toBe(200);
    expect((await send("bob", jpeg)).status).toBe(200);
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
    expect(response.body.data.avatarUrl).toBe(download);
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
    expect(migrated.body.data.avatarUrl).toBe(download);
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
      return { publicId: `photo-${id}` };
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
    expect((await read()).body.data).toEqual({ ...profile, avatarUrl: download,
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
    await request(app).get("/ready/account-deletion").expect("Kraxler-Account-Deletion", "identity-first")
      .expect(200, { status: "ready" });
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

  const prepare = (token = "alice", apple = false) => request(app)
    .post("/api/v1/me/account/prepare" + (apple ? "-apple" : ""))
    .auth(token, { type: "bearer" }).send({ confirm: true });

  const seedPrivateData = async () => {
    await UserProfileModel.create({ userId: "alice", ...profile, avatarPublicId: uploadedPhoto.publicId });
    await PersonalRouteModel.create({
      userId: "alice", routeId: new Types.ObjectId(), isSaved: true, tickedAt: new Date(),
    });
  };
  const expectIntact = async () => {
    expect(await UserProfileModel.findOne({ userId: "alice" })).toMatchObject({
      displayName: "Tobias", avatarPublicId: uploadedPhoto.publicId,
    });
    expect(await PersonalRouteModel.findOne({ userId: "alice" })).toMatchObject({
      isSaved: true, tickedAt: expect.any(Date),
    });
    expect(avatars.remove).not.toHaveBeenCalled();
  };
  const reconcile = async (expired = false) => {
    await AccountActivity.updateMany({ pendingUid: { $exists: true } }, {
      $set: { checkAfter: new Date(0), ...(expired && { observeUntil: new Date(0) }) },
    });
    await reconcileDeletions(identity, avatars);
  };

  it("keeps all data if Firebase refuses removal, restores access and accepts a fresh attempt", async () => {
    await seedPrivateData();
    await prepare().expect(200, { data: { prepared: true } });
    await prepare().expect(200);
    await expectIntact();
    await request(app).get("/api/v1/me/profile").auth("alice", { type: "bearer" }).expect(200);
    identity.remove.mockRejectedValueOnce(new Error("offline"));
    await remove("alice", "identity").expect(503);
    await expectIntact();
    await request(app).get("/api/v1/me/profile").auth("alice", { type: "bearer" }).expect(200);
    await request(app).get("/api/v1/me/routes").auth("alice", { type: "bearer" }).expect(200);
    await request(app).get("/api/v1/me/profile").auth("cached", { type: "bearer" }).expect(401);
    await request(app).put("/api/v1/me/profile").auth("cached", { type: "bearer" }).send(profile).expect(401);
    await prepare().expect(200);
    await remove("alice", "identity").expect(200);
    expect(identity.remove).toHaveBeenCalledTimes(2);
    expect(avatars.remove).toHaveBeenCalledExactlyOnceWith(uploadedPhoto.publicId);
    expect(await UserProfileModel.countDocuments()).toBe(0);
    expect(await PersonalRouteModel.countDocuments()).toBe(0);
  });

  it("accepts a lost Firebase response only when the identity is confirmed absent", async () => {
    await seedPrivateData();
    await prepare().expect(200);
    identity.remove.mockRejectedValueOnce(new Error("timeout"));
    identity.isAbsent.mockResolvedValueOnce(true);
    await remove("alice", "identity").expect(200);
    expect(await UserProfileModel.countDocuments()).toBe(0);
  });

  it("preserves uncertain outcomes across restart without ever retrying identity removal from a worker", async () => {
    await seedPrivateData();
    await prepare().expect(200);
    identity.remove.mockRejectedValueOnce(new Error("timeout"));
    identity.isAbsent.mockRejectedValueOnce(new Error("unavailable"));
    await remove("alice", "identity").expect(503);
    await expectIntact();
    const pending = await AccountActivity.findOne({ pendingUid: "alice" }).lean();
    expect(pending?.expiresAt).toBeUndefined();
    await reconcile(true);
    await expectIntact();
    expect(await AccountActivity.countDocuments()).toBe(0);
    expect(identity.remove).toHaveBeenCalledTimes(1);
  });

  it("only observes fresh Apple deletions and cleans up after an on-device Firebase deletion", async () => {
    await seedPrivateData();
    await prepare("apple", true).expect(401);
    await prepare("recent-apple").expect(403);
    await prepare("alice", true).expect(403);
    await prepare("recent-apple", true).expect(200);
    await remove("alice", "identity").expect(409);
    await reconcile();
    await expectIntact();
    await request(app).get("/api/v1/me/profile").auth("alice", { type: "bearer" }).expect(200);
    identity.isAbsent.mockResolvedValueOnce(true);
    await reconcile();
    expect(identity.remove).not.toHaveBeenCalled();
    expect(avatars.remove).toHaveBeenCalledExactlyOnceWith(uploadedPhoto.publicId);
    expect(await UserProfileModel.countDocuments()).toBe(0);
    expect(await PersonalRouteModel.countDocuments()).toBe(0);
    expect(await AccountActivity.countDocuments({ pendingUid: { $exists: true } })).toBe(0);
    await request(app).get("/api/v1/me/profile").auth("alice", { type: "bearer" }).expect(409);
  });

  it("an abandoned preparation releases all data without ever deleting the sign-in account", async () => {
    await seedPrivateData();
    await prepare().expect(200);
    await reconcile(true);
    await expectIntact();
    await request(app).get("/api/v1/me/profile").auth("alice", { type: "bearer" }).expect(200);
    await remove("alice", "identity").expect(409);
    expect(identity.remove).not.toHaveBeenCalled();
  });

  it("never extends permission to commit when the reconciliation worker retries", async () => {
    await prepare().expect(200);
    await AccountActivity.updateOne({ pendingUid: "alice" }, { $set: { commitUntil: new Date(0) } });
    await reconcile();
    await remove("alice", "identity").expect(409);
    expect(identity.remove).not.toHaveBeenCalled();
  });

  it("only allows one active identity removal for concurrent requests", async () => {
    await seedPrivateData();
    await prepare().expect(200);
    identity.remove.mockImplementationOnce(async () => {
      await prepare().expect(409);
      await remove("alice", "identity").expect(409);
      await expectIntact();
    });
    await remove("alice", "identity").expect(200);
    expect(identity.remove).toHaveBeenCalledTimes(1);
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

  it("retries cleanup after identity deletion while blocking old tokens and protecting other accounts", async () => {
    await seedPrivateData();
    await UserProfileModel.create({ userId: "bob", ...profile });
    await prepare().expect(200);
    avatars.remove.mockRejectedValueOnce(new ApiError(503, "avatar_storage_unavailable", "Try again."));
    await remove("alice", "identity").expect(202, { data: { identityDeleted: true, cleanupPending: true } });
    expect((await UserProfileModel.findOne({ userId: "alice" }))?.avatarPublicId).toBe(uploadedPhoto.publicId);
    await request(app).get("/api/v1/me/routes").auth("alice", { type: "bearer" }).expect(409);
    await request(app).put("/api/v1/me/profile").auth("alice", { type: "bearer" }).send(profile).expect(409);
    await request(app).put("/api/v1/me/profile/preferences").auth("alice", { type: "bearer" })
      .send({ styles: [] }).expect(409);
    await reconcile();
    await reconcile();
    expect(avatars.remove).toHaveBeenCalledTimes(2);
    expect(identity.remove).toHaveBeenCalledTimes(1);
    expect(await UserProfileModel.findOne({ userId: "alice" })).toBeNull();
    expect((await UserProfileModel.findOne({ userId: "bob" }))?.displayName).toBe(profile.displayName);
    expect(await AccountActivity.countDocuments({ pendingUid: { $exists: true } })).toBe(0);
  });

  it("refuses to finish while a private write is still in flight", async () => {
    await withPrivateWrite("alice", async () => {
      await erase().expect(409);
      await UserProfileModel.create({ userId: "alice", ...profile });
    });
    await erase().expect(200);
    expect(await UserProfileModel.countDocuments()).toBe(1);
    identity.isAbsent.mockResolvedValueOnce(true);
    await reconcile();
    expect(await UserProfileModel.countDocuments()).toBe(0);
  });
});
