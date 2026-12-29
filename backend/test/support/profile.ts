import { afterEach, beforeEach, expect, vi } from "vitest";

import type { AuthTokenVerifier } from "../../src/auth/auth-token.js";
import { createApp } from "../../src/app.js";
import { InvalidAuthTokenError } from "../../src/auth/auth-token.js";
import { useTestDatabase } from "./database.js";
import { UserProfileModel } from "../../src/modules/profile/profile.model.js";
import { AccountActivity } from "../../src/modules/deletion/account-deletion.js";
import { PersonalRouteModel } from "../../src/modules/personal-routes/personal-route.model.js";

export const uploadedPhoto = {
  url: "https://res.cloudinary.com/kraxler/image/upload/v1/kraxler/test/avatars/photo.jpg",
  publicId: "kraxler/test/avatars/photo",
};
export const download = "https://api.cloudinary.com/v1_1/kraxler/image/download?signature=temporary";
export const avatars = { upload: vi.fn(), remove: vi.fn(), downloadUrl: vi.fn() };

export const identity = { available: vi.fn(), remove: vi.fn(), isAbsent: vi.fn() };

const verifyAuthToken: AuthTokenVerifier = async (token, checkRevoked) => {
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
};

export let app: ReturnType<typeof createApp>;
export const profile = { displayName: "Tobias", avatarBase64: null, usesDefaultAvatar: false };
beforeEach(() => {
  app = createApp({ verifyAuthToken, avatarStorage: avatars, identityDeletion: identity });
  identity.isAbsent.mockReset().mockResolvedValue(false);
  identity.available.mockReset().mockResolvedValue(true);
  identity.remove.mockReset().mockResolvedValue(undefined);
  avatars.upload.mockReset().mockResolvedValue({ publicId: uploadedPhoto.publicId });
  avatars.downloadUrl.mockReset().mockReturnValue(download);
  avatars.remove.mockReset().mockResolvedValue(undefined);
});

useTestDatabase(UserProfileModel);
afterEach(async () => {
  await AccountActivity.deleteMany({});
  await UserProfileModel.deleteMany({});
  await PersonalRouteModel.deleteMany({});
});
