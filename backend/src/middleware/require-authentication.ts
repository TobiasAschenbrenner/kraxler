import type { RequestHandler } from "express";

import {
  InvalidAuthTokenError,
  type AuthTokenVerifier,
} from "../auth/auth-token.js";
import { ApiError } from "../errors/api-error.js";

export const createRequireAuthentication = (
  verifyAuthToken: AuthTokenVerifier,
  session: "standard" | "active" | "recent" = "standard",
): RequestHandler =>
  async (request, response, next) => {
    const authorization = request.header("authorization");
    const [scheme, idToken, ...remainingParts] = authorization?.split(" ") ?? [];

    if (
      scheme?.toLowerCase() !== "bearer" ||
      idToken === undefined ||
      idToken.length === 0 ||
      remainingParts.length > 0
    ) {
      next(
        new ApiError(
          401,
          "authentication_required",
          "A Firebase ID token is required.",
        ),
      );
      return;
    }

    try {
      const authenticatedUser = await verifyAuthToken(idToken, session !== "standard");
      if (session !== "standard") {
        const age = Math.floor(Date.now() / 1000) - (authenticatedUser.authTime ?? NaN);
        if (!Number.isFinite(age) || age < -30 || (authenticatedUser.authTime ?? 0) <= 0) {
          throw new InvalidAuthTokenError();
        }
        if (session === "recent" && age > 300) {
          throw new ApiError(401, "recent_login_required", "Sign in again before deleting your account.");
        }
      }
      response.set("Cache-Control", "private, no-store");
      response.locals.signInProvider = authenticatedUser.provider;
      response.locals.authenticatedUserId = authenticatedUser.userId;
      next();
    } catch (error) {
      if (error instanceof InvalidAuthTokenError) {
        next(new ApiError(401, "invalid_authentication_token", error.message));
        return;
      }

      next(error);
    }
  };
