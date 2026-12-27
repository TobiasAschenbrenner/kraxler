import { createHash, randomUUID } from "node:crypto";
import { Router, type RequestHandler } from "express";
import { model, Schema } from "mongoose";
import { z } from "zod";

import type { AuthTokenVerifier } from "../../auth/auth-token.js";
import type { IdentityDeletion } from "../../auth/identity-deletion.js";
import { ApiError } from "../../errors/api-error.js";
import { createRequireAuthentication } from "../../middleware/require-authentication.js";
import { PersonalRouteModel } from "../personal-routes/personal-route.model.js";
import type { AvatarStorage } from "../profile/avatar-storage.js";
import { UserProfileModel } from "../profile/profile.model.js";

// A pending job holds only the UID needed to recheck Firebase. It has no TTL
// until resolved. Never copy profile contents, provider credentials or tokens.
const activitySchema = new Schema({
  _id: { type: String, required: true },
  writerFor: { type: String, index: true },
  expiresAt: { type: Date, expires: 0 },
  pendingUid: String,
  provider: String,
  checkAfter: { type: Date, index: true },
  observeUntil: Date,
  commitUntil: Date,
  released: Boolean,
  lease: String,
  identityDeleted: Boolean,
}, { versionKey: false });
export const AccountActivity = model("AccountActivity", activitySchema);
const key = (uid: string) => createHash("sha256").update(uid).digest("hex");
const blocked = () => new ApiError(409, "account_deletion_pending", "Account deletion in progress.");
const unavailable = () => new ApiError(503, "deletion_unavailable", "Retry account deletion.");
const after = (seconds: number) => new Date(Date.now() + seconds * 1000);

const activityFor = (uid: string) => ({
  _id: key(uid), $or: [{ pendingUid: { $exists: true } }, { expiresAt: { $gt: new Date() } }],
});

// During preparation and recovery, require an active Firebase account on
// every private request. A cached token cannot restore access after deletion.
export function protectPrivateAccess(verify: AuthTokenVerifier): RequestHandler {
  const recheck = createRequireAuthentication(verify, "active");
  return async (req, res, next) => {
    const uid = res.locals.authenticatedUserId as string;
    const job = await AccountActivity.findOne(activityFor(uid)).select("released").lean();
    if (!job) return next();
    if (!job.released) throw blocked();
    return recheck(req, res, next);
  };
}

// Register before checking the barrier. Deletion does the reverse, so even
// requests on different server processes cannot both pass their checks.
// Expire abandoned writers after a crash, well beyond the avatar upload timeout.
export async function withPrivateWrite<T>(uid: string, write: () => Promise<T>): Promise<T> {
  const writerFor = key(uid);
  const writer = await AccountActivity.create({
    _id: randomUUID(), writerFor, expiresAt: new Date(Date.now() + 5 * 60_000),
  });
  try {
    if (await AccountActivity.exists({ ...activityFor(uid), released: { $ne: true } })) throw blocked();
    return await write();
  } finally {
    await writer.deleteOne();
  }
}

// A cleanup lease belongs to one attempt. Repeating any step after a crash is
// safe, including Cloudinary removal when the photo has already disappeared.
async function purge(uid: string, lease: string, avatars: AvatarStorage) {
  const match = { _id: key(uid), pendingUid: uid, lease };
  const acquired = await AccountActivity.updateOne(match, { $set: { identityDeleted: true } });
  if (!acquired.matchedCount) throw blocked();
  const profile = await UserProfileModel.findOne({ userId: uid }).select("avatarPublicId").lean();
  if (profile?.avatarPublicId) await avatars.remove(profile.avatarPublicId);
  await PersonalRouteModel.deleteMany({ userId: uid });
  await UserProfileModel.deleteOne({ userId: uid });
  // Only a digest remains to fence old tokens. A new registration has a new UID.
  await AccountActivity.updateOne(match, {
    $unset: {
      pendingUid: 1, provider: 1, lease: 1, checkAfter: 1, identityDeleted: 1,
      observeUntil: 1, commitUntil: 1, released: 1,
    },
    $set: { expiresAt: after(7200) },
  });
}

// Never issue a Firebase delete from a timer. Only inspect the outcome of an
// already confirmed request. An existing account wins, even after a restart.
export async function reconcileDeletions(identity: IdentityDeletion, avatars: AvatarStorage) {
  for (let count = 0; count < 20; count++) {
    const lease = randomUUID();
    const job = await AccountActivity.findOneAndUpdate(
      { pendingUid: { $exists: true }, checkAfter: { $lte: new Date() } },
      { $set: { lease, checkAfter: after(120) } },
      { sort: { checkAfter: 1 }, returnDocument: "after" },
    ).lean();
    if (!job?.pendingUid) break;
    try {
      if (job.identityDeleted || await identity.isAbsent(job.pendingUid)) {
        // A late on-device deletion can follow a released, still-live session.
        await AccountActivity.updateOne({ _id: job._id, lease }, { $unset: { released: 1 } });
        if (await AccountActivity.exists({ writerFor: job._id, expiresAt: { $gt: new Date() } })) continue;
        await purge(job.pendingUid, lease, avatars);
      } else if (job.observeUntil && job.observeUntil > new Date()) {
        // Firebase still has the account. Restore access, but keep watching for
        // a late response from an in-flight Apple deletion.
        await AccountActivity.updateOne({ _id: job._id, lease }, {
          $unset: { lease: 1 }, $set: { released: true, checkAfter: after(30) },
        });
      } else {
        await AccountActivity.deleteOne({ _id: job._id, lease });
      }
    } catch {
      // Preserve the job on ambiguous responses and retry after the lease.
      console.warn("Account cleanup pending. Will retry.");
    }
  }
}

export function createAccountDeletionRouter(
  verify: AuthTokenVerifier, avatars: AvatarStorage, identity?: IdentityDeletion,
) {
  const router = Router();
  const confirm: RequestHandler = (req, _res, next) => {
    if (!z.strictObject({ confirm: z.literal(true) }).safeParse(req.body).success) {
      throw new ApiError(400, "confirmation_required", "Confirm account deletion.");
    }
    next();
  };
  const supportedProvider: RequestHandler = (_req, res, next) => {
    if (!["password", "google.com"].includes(res.locals.signInProvider)) {
      throw new ApiError(403, "unsupported_provider", "Use provider authorization for account deletion.");
    }
    next();
  };
  const active = createRequireAuthentication(verify, "active");
  const recent = createRequireAuthentication(verify, "recent");
  const stage: RequestHandler = async (req, res) => {
    const uid = res.locals.authenticatedUserId as string;
    const provider = res.locals.signInProvider as string;
    if (!identity || !["password", "google.com", "apple.com"].includes(provider)) throw unavailable();
    if (provider !== "apple.com" && !await identity.available().catch(() => false)) {
      throw new ApiError(412, "deletion_unavailable", "Account deletion is temporarily unavailable.");
    }
    const digest = key(uid);
    const onDevice = provider === "apple.com" || req.path === "/me/account-data";
    // Keep originals in place. With the new protocol a real sign-in works
    // immediately, even when the prepare response never reached the device.
    // Retry a lost prepare response, but never replace a commit or a tombstone.
    try {
      await AccountActivity.updateOne(
        { _id: digest, pendingUid: uid, provider, lease: { $exists: false } },
        {
          $set: {
            checkAfter: after(onDevice ? 5 : 120), observeUntil: after(600),
            commitUntil: after(120), released: req.method === "POST",
          },
        }, { upsert: true },
      );
    } catch (error) {
      if (error && typeof error === "object" && "code" in error && error.code === 11000) throw blocked();
      throw error;
    }
    if (await AccountActivity.exists({ writerFor: digest, expiresAt: { $gt: new Date() } })) {
      // A retry can race an earlier on-device confirmation. Keep observing it.
      await AccountActivity.updateOne({ _id: digest, pendingUid: uid, lease: { $exists: false } }, {
        $set: { released: true }, $unset: { commitUntil: 1 },
      });
      throw new ApiError(409, "save_in_progress", "Wait for the current save to finish and try again.");
    }
    // Older builds use "erased" for removal from the visible account. Physical
    // erasure is deferred for them too, including on-device Apple deletion.
    res.json({ data: req.method === "POST" ? { prepared: true } : { erased: true } });
  };
  router.post("/me/account/prepare", active, confirm, supportedProvider, stage);
  router.post("/me/account/prepare-apple", recent, confirm, (_req, res, next) => {
    if (res.locals.signInProvider !== "apple.com") throw new ApiError(403, "unsupported_provider", "Use Apple.");
    next();
  }, stage);
  router.delete("/me/account-data", recent, confirm, stage);
  router.delete("/me/account/data", active, confirm, supportedProvider, stage);

  router.delete("/me/account", active, confirm, supportedProvider, async (_req, res) => {
    if (!identity) throw unavailable();
    const uid = res.locals.authenticatedUserId as string;
    const lease = randomUUID();
    const match = { _id: key(uid), pendingUid: uid, provider: res.locals.signInProvider as string };
    const job = await AccountActivity.findOneAndUpdate(
      { ...match, lease: { $exists: false }, commitUntil: { $gt: new Date() } },
      { $set: { lease, checkAfter: after(120) }, $unset: { released: 1 } },
    );
    if (!job) throw blocked();
    if (await AccountActivity.exists({ writerFor: match._id, expiresAt: { $gt: new Date() } })) {
      await AccountActivity.updateOne({ ...match, lease }, { $unset: { lease: 1 }, $set: { released: true } });
      throw blocked();
    }
    try {
      await identity.remove(uid);
    } catch {
      // A timeout may mean Firebase succeeded. Unknown status leaves the
      // durable job in place. A live identity can retry the same commit.
      const absent = await identity.isAbsent(uid).catch(() => undefined);
      if (absent !== true) {
        // A subsequent commit still requires a revocation-checked active token.
        await AccountActivity.updateOne({ ...match, lease }, {
          $unset: { lease: 1 }, $set: { released: true, checkAfter: after(absent === false ? 120 : 5) },
        });
        throw unavailable();
      }
    }
    try {
      await purge(uid, lease, avatars);
      res.json({ data: { identityDeleted: true } });
    } catch {
      // The identity is gone. Retrying sign-in cannot fix Cloudinary or Mongo.
      // The durable job will resume this work without another user action.
      res.status(202).json({ data: { identityDeleted: true, cleanupPending: true } });
    }
  });
  return router;
}
