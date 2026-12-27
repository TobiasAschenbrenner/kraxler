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

// No email, token or raw UID. Keep a barrier beyond the lifetime of an already
// issued ID token. A new registration with the same email gets a different UID.
const activitySchema = new Schema({
  _id: { type: String, required: true },
  dataErased: Boolean,
  writerFor: { type: String, index: true },
  expiresAt: { type: Date, required: true, expires: 0 },
}, { versionKey: false });
export const AccountActivity = model("AccountActivity", activitySchema);
const key = (uid: string) => createHash("sha256").update(uid).digest("hex");
const blocked = () => new ApiError(409, "account_deletion_pending", "Account deletion in progress.");

// Register before checking the barrier. Deletion does the reverse, so even
// requests on different server processes cannot both pass their checks.
// Expire abandoned writers after a crash, well beyond the avatar upload timeout.
export async function withPrivateWrite<T>(uid: string, write: () => Promise<T>): Promise<T> {
  const writerFor = key(uid);
  const writer = await AccountActivity.create({
    _id: randomUUID(), writerFor, expiresAt: new Date(Date.now() + 5 * 60_000),
  });
  try {
    if (await AccountActivity.exists({ _id: writerFor, expiresAt: { $gt: new Date() } })) throw blocked();
    return await write();
  } finally {
    await writer.deleteOne();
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
  const eraseData: RequestHandler = async (_req, res) => {
    const userId = res.locals.authenticatedUserId as string;
    const digest = key(userId);
    await AccountActivity.updateOne({ _id: digest }, {
      $set: { dataErased: false },
      $max: { expiresAt: new Date(Date.now() + 2 * 60 * 60_000) },
    }, { upsert: true });
    if (await AccountActivity.exists({ writerFor: digest, expiresAt: { $gt: new Date() } })) {
      throw new ApiError(409, "save_in_progress", "Wait for the current save to finish and try again.");
    }

    // Retain the avatar reference until removal succeeds. All steps are
    // idempotent, including retries after losing the final response.
    const profile = await UserProfileModel.findOne({ userId }).select("avatarPublicId").lean();
    if (profile?.avatarPublicId) await avatars.remove(profile.avatarPublicId);
    await PersonalRouteModel.deleteMany({ userId });
    await UserProfileModel.deleteOne({ userId });
    await AccountActivity.updateOne({ _id: digest }, { $set: { dataErased: true } });
    res.json({ data: { erased: true } });
  };

  // Apple and older builds delete the identity on the device after cleanup.
  router.delete("/me/account-data", createRequireAuthentication(verify, "recent"), confirm, eraseData);

  // The new client clears its own private caches and optional downloads between
  // these calls. Both requests must independently authenticate the same owner.
  const active = createRequireAuthentication(verify, "active");
  router.delete("/me/account/data", active, confirm, supportedProvider, async (_req, _res, next) => {
    if (!identity || !await identity.available().catch(() => false)) {
      throw new ApiError(412, "deletion_unavailable", "Account deletion is temporarily unavailable.");
    }
    next();
  }, eraseData);

  router.delete("/me/account", active, confirm, supportedProvider, async (_req, res) => {
    const userId = res.locals.authenticatedUserId as string;
    const barrier = await AccountActivity.findOneAndUpdate(
      { _id: key(userId), dataErased: true, expiresAt: { $gt: new Date() } },
      { $max: { expiresAt: new Date(Date.now() + 2 * 60 * 60_000) } },
    );
    if (!barrier) throw new ApiError(409, "cleanup_required", "Repeat account cleanup first.");
    if (!identity) throw new ApiError(503, "deletion_unavailable", "Try again later.");
    try {
      await identity.remove(userId);
    } catch {
      throw new ApiError(503, "identity_deletion_failed", "Retry account deletion.");
    }
    res.json({ data: { identityDeleted: true } });
  });
  return router;
}
