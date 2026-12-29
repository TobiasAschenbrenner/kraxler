import sharp from "sharp";
import { describe, expect, it, vi } from "vitest";
import request from "supertest";
import { createApp } from "../src/app.js";
import { UserProfileModel } from "../src/modules/profile/profile.model.js";
import { ApiError } from "../src/errors/api-error.js";
import { createAvatarStorage } from "../src/modules/profile/avatar-storage.js";
import { app, avatars, download, profile, uploadedPhoto } from "./support/profile.js";

const jpeg = (await sharp({ create: { width: 256, height: 256, channels: 3, background: "blue" } })
  .jpeg().toBuffer()).toString("base64");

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
