import { Router } from "express";

import type { AuthTokenVerifier } from "../../auth/auth-token.js";
import { createRequireAuthentication } from "../../middleware/require-authentication.js";
import { protectPrivateAccess } from "../deletion/account-deletion.js";
import { createAvatarAllowance } from "./avatar-image.js";
import type { AvatarStorage } from "./avatar-storage.js";
import { createGetProfile, createUpdateProfile, putPreferences } from "./profile.controller.js";

export const createProfileRouter = (verifyAuthToken: AuthTokenVerifier, avatars: AvatarStorage): Router => {
  const router = Router();
  router.use("/me/profile", createRequireAuthentication(verifyAuthToken), protectPrivateAccess(verifyAuthToken));
  router.get("/me/profile", createGetProfile(avatars));
  router.put("/me/profile", createUpdateProfile(avatars, createAvatarAllowance()));
  router.put("/me/profile/preferences", putPreferences);
  return router;
};
