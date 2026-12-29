import { Types } from "mongoose";
import { describe, expect, it } from "vitest";
import request from "supertest";
import { UserProfileModel } from "../src/modules/profile/profile.model.js";
import { ApiError } from "../src/errors/api-error.js";
import { AccountActivity, reconcileDeletions, withPrivateWrite } from "../src/modules/deletion/account-deletion.js";
import { PersonalRouteModel } from "../src/modules/personal-routes/personal-route.model.js";
import { app, avatars, identity, profile, uploadedPhoto } from "./support/profile.js";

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
