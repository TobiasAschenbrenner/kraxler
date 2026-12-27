import express from "express";
import helmet from "helmet";

import {
  type AuthTokenVerifier,
  verifyFirebaseAuthToken,
} from "./auth/auth-token.js";
import { createEmailActionRouter } from "./auth/email-actions.js";
import { firebaseIdentityDeletion, type IdentityDeletion } from "./auth/identity-deletion.js";
import { environment } from "./config/environment.js";
import { errorHandler, notFoundHandler } from "./middleware/error-handler.js";
import { createRequestLogger } from "./middleware/request-logger.js";
import { areaRouter } from "./modules/areas/area.routes.js";
import { createAccountDeletionRouter } from "./modules/deletion/account-deletion.js";
import { accountDeletionReadiness, healthRouter } from "./modules/health/health.routes.js";
import { createPersonalRouteRouter } from "./modules/personal-routes/personal-route.routes.js";
import { createProfileRouter } from "./modules/profile/profile.routes.js";
import { type AvatarStorage, createAvatarStorage } from "./modules/profile/avatar-storage.js";
import { routeRouter } from "./modules/routes/route.routes.js";
import { searchRouter } from "./modules/search/search.routes.js";

interface AppDependencies {
  verifyAuthToken: AuthTokenVerifier;
  avatarStorage?: AvatarStorage;
  identityDeletion?: IdentityDeletion;
}

export const createApp = (
  dependencies: AppDependencies = {
    verifyAuthToken: verifyFirebaseAuthToken,
    identityDeletion: firebaseIdentityDeletion,
  },
) => {
  const expressApp = express();

  expressApp.disable("x-powered-by");
  expressApp.use(helmet());

  // Action codes are single-use credentials. Keep their URLs out of HTTP logs.
  expressApp.use("/account", createEmailActionRouter());

  if (environment.nodeEnv !== "test") {
    expressApp.use(createRequestLogger());
  }

  expressApp.use(express.json({ limit: "100kb" }));
  expressApp.use(healthRouter);
  expressApp.get("/ready/account-deletion", accountDeletionReadiness(dependencies.identityDeletion));
  expressApp.use("/api/v1", areaRouter);
  expressApp.use("/api/v1", routeRouter);
  expressApp.use("/api/v1", searchRouter);
  const avatars = dependencies.avatarStorage ?? createAvatarStorage();
  expressApp.use("/api/v1", createAccountDeletionRouter(
    dependencies.verifyAuthToken, avatars, dependencies.identityDeletion,
  ));
  expressApp.use("/api/v1", createProfileRouter(dependencies.verifyAuthToken, avatars));
  expressApp.use(
    "/api/v1",
    createPersonalRouteRouter(dependencies.verifyAuthToken),
  );

  expressApp.use(notFoundHandler);
  expressApp.use(errorHandler);

  return expressApp;
};

export const app = createApp();
