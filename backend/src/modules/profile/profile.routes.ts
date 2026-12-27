import { Router } from "express";

import type { AuthTokenVerifier } from "../../auth/auth-token.js";
import { createRequireAuthentication } from "../../middleware/require-authentication.js";
import { protectPrivateAccess } from "../deletion/account-deletion.js";
import type { AvatarStorage } from "./avatar-storage.js";
import { createUpdateProfile, getProfile, putPreferences } from "./profile.controller.js";

export const createProfileRouter = (verifyAuthToken: AuthTokenVerifier, avatars: AvatarStorage): Router => {
  const router = Router();
  router.use("/me/profile", createRequireAuthentication(verifyAuthToken), protectPrivateAccess(verifyAuthToken));
  router.get("/me/profile", getProfile);
  router.put("/me/profile", createUpdateProfile(avatars));
  router.put("/me/profile/preferences", putPreferences);
  return router;
};
