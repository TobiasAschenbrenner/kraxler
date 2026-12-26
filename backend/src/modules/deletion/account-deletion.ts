import { createHash, randomUUID } from "node:crypto";
import { Router } from "express";
import { model, Schema } from "mongoose";
import { z } from "zod";

import type { AuthTokenVerifier } from "../../auth/auth-token.js";
import { ApiError } from "../../errors/api-error.js";
import { createRequireAuthentication } from "../../middleware/require-authentication.js";
import { PersonalRouteModel } from "../personal-routes/personal-route.model.js";
import type { AvatarStorage } from "../profile/avatar-storage.js";
import { UserProfileModel } from "../profile/profile.model.js";

// No email, token or raw UID. Keep a barrier beyond the lifetime of an already
// issued ID token. A new registration with the same email gets a different UID.
const activitySchema = new Schema({
  _id: { type: String, required: true },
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

export function createAccountDeletionRouter(verify: AuthTokenVerifier, avatars: AvatarStorage) {
  const router = Router();
  router.delete("/me/account-data", createRequireAuthentication(verify, true), async (req, res) => {
    if (!z.strictObject({ confirm: z.literal(true) }).safeParse(req.body).success) {
      throw new ApiError(400, "confirmation_required", "Confirm account deletion.");
    }
    const userId = res.locals.authenticatedUserId as string;
    const digest = key(userId);
    await AccountActivity.updateOne({ _id: digest }, {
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
    res.json({ data: { erased: true } });
  });
  return router;
}
