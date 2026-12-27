import type { RequestHandler } from "express";

import { withPrivateWrite } from "../deletion/account-deletion.js";
import { ApiError } from "../../errors/api-error.js";
import type { AvatarStorage } from "./avatar-storage.js";
import { getUserProfile, updatePreferences, updateUserProfile } from "./profile.service.js";
import { preferencesSchema, profileSchema } from "./profile.validation.js";

export const createGetProfile = (avatars: AvatarStorage): RequestHandler => async (_request, response) => {
  const data = await getUserProfile(response.locals.authenticatedUserId as string, avatars);
  response.json({ data, supportsPreferences: true, supportsAccountDeletion: true });
};

export const createUpdateProfile = (
  avatars: AvatarStorage, allowPhoto: (uid: string) => void,
): RequestHandler => async (request, response) => {
  const parsed = profileSchema.safeParse(request.body);
  if (!parsed.success) {
    throw new ApiError(400, "invalid_profile", "Use a name up to 80 characters and a JPEG photo smaller than 48 KB.");
  }
  const uid = response.locals.authenticatedUserId as string;
  if (parsed.data.avatarBase64 !== null) allowPhoto(uid);
  const profile = await withPrivateWrite(uid, () => updateUserProfile(
    uid, parsed.data, avatars,
    (publicId) => request.log?.warn({ event: "avatar_cleanup_failed", publicId }, "Avatar cleanup failed."),
  ));
  response.json({ data: profile });
};

export const putPreferences: RequestHandler = async (request, response) => {
  const parsed = preferencesSchema.safeParse(request.body);
  if (!parsed.success) {
    throw new ApiError(400, "invalid_preferences", "Choose valid disciplines and grade ranges.");
  }
  const uid = response.locals.authenticatedUserId as string;
  const data = await withPrivateWrite(uid, () => updatePreferences(uid, parsed.data));
  response.json({ data });
};
