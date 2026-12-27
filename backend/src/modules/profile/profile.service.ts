import { ApiError } from "../../errors/api-error.js";
import type { AvatarStorage, StoredAvatar } from "./avatar-storage.js";
import { UserProfileModel, type UserProfile } from "./profile.model.js";
import type { ProfilePreferences, ProfileUpdate } from "./profile.validation.js";

type ProfileFields = Pick<UserProfile, "displayName" | "avatarBase64" | "avatarUrl" | "avatarPublicId" | "usesDefaultAvatar" | "preferences">;

const serializeProfile = (profile: ProfileFields | null, avatars: AvatarStorage) => ({
  displayName: profile?.displayName ?? null,
  avatarBase64: profile?.avatarBase64 ?? null,
  // Only public legacy records have a stored URL. Sign new links on each owner response.
  avatarUrl: profile?.avatarUrl ?? (profile?.avatarPublicId ? avatars.downloadUrl(profile.avatarPublicId) : null),
  usesDefaultAvatar: profile?.usesDefaultAvatar ?? false,
  ...(profile?.preferences && { preferences: profile.preferences }),
});

export const getUserProfile = async (userId: string, avatars: AvatarStorage) =>
  serializeProfile(await UserProfileModel.findOne({ userId }).lean().exec(), avatars);

// Only touch preference fields. Profile edits and avatar cleanup have a separate lifecycle.
export const updatePreferences = async (userId: string, update: ProfilePreferences) => {
  const profile = await UserProfileModel.findOneAndUpdate(
    { userId },
    {
      $set: {
        "preferences.styles": update.styles,
        ...(update.onboarding && { "preferences.onboarding": update.onboarding }),
      },
    },
    { upsert: true, returnDocument: "after", runValidators: true },
  ).lean().exec();
  return profile.preferences;
};

export const updateUserProfile = async (
  userId: string,
  update: ProfileUpdate,
  avatars: AvatarStorage,
  onCleanupFailure: (publicId: string) => void,
) => {
  const current = await UserProfileModel.findOne({ userId }).lean().exec();
  let uploaded: StoredAvatar | undefined;
  const removeUnused = async (publicId: string): Promise<void> => {
    try { await avatars.remove(publicId); }
    catch { onCleanupFailure(publicId); }
  };
  if (update.avatarBase64 !== null) {
    uploaded = await avatars.upload(Buffer.from(update.avatarBase64, "base64"));
  }
  const clearPhoto = update.usesDefaultAvatar;
  let profile;
  try {
    profile = await UserProfileModel.findOneAndUpdate(
      current
        ? { _id: current._id, __v: current.__v ?? { $exists: false } }
        : { userId, __v: { $exists: false } },
      { $set: {
        userId,
        displayName: update.displayName,
        usesDefaultAvatar: clearPhoto,
        avatarBase64: uploaded || clearPhoto ? null : current?.avatarBase64 ?? null,
        avatarUrl: uploaded || clearPhoto ? null : current?.avatarUrl ?? null,
        avatarPublicId: uploaded?.publicId ?? (clearPhoto ? null : current?.avatarPublicId ?? null),
        __v: (current?.__v ?? 0) + 1,
      } },
      { upsert: current === null, returnDocument: "after", runValidators: true },
    ).lean().exec();
    if (!profile) throw new ApiError(409, "profile_changed", "Profile changed. Try again.");
  } catch (error) {
    if (uploaded) await removeUnused(uploaded.publicId);
    if (error && typeof error === "object" && "code" in error && error.code === 11000) {
      throw new ApiError(409, "profile_changed", "Profile changed. Try again.");
    }
    throw error;
  }
  if (current?.avatarPublicId && current.avatarPublicId !== profile.avatarPublicId) {
    await removeUnused(current.avatarPublicId);
  }
  return serializeProfile(profile, avatars);
};
