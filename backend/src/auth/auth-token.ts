import {
  applicationDefault,
  getApps,
  initializeApp,
  type App,
} from "firebase-admin/app";
import { getAuth, type DecodedIdToken } from "firebase-admin/auth";

import { ApiError } from "../errors/api-error.js";
import { environment } from "../config/environment.js";

export interface AuthenticatedUser {
  userId: string;
}

export type AuthTokenVerifier = (
  idToken: string,
) => Promise<AuthenticatedUser>;

export class InvalidAuthTokenError extends Error {
  public constructor() {
    super("The authentication token is invalid or expired.");
    this.name = "InvalidAuthTokenError";
  }
}

let firebaseApp: App | undefined;

const getFirebaseApp = (): App => {
  if (firebaseApp !== undefined) {
    return firebaseApp;
  }

  if (environment.firebaseProjectId === undefined) {
    throw new ApiError(
      503,
      "authentication_unavailable",
      "Authentication is not configured on this server.",
    );
  }

  firebaseApp =
    getApps()[0] ??
    initializeApp({
      credential: applicationDefault(),
      projectId: environment.firebaseProjectId,
    });

  return firebaseApp;
};

// Only call this after the Admin SDK has verified the token and its issuer.
export function accountForVerifiedToken(
  token: Pick<DecodedIdToken, "uid" | "email_verified" | "firebase">,
): AuthenticatedUser {
  const provider = token.firebase?.sign_in_provider;
  if (provider === "password") {
    if (token.email_verified !== true) {
      throw new ApiError(403, "email_verification_required", "Verify your email to continue.");
    }
  } else if (provider !== "apple.com" && provider !== "google.com") {
    throw new InvalidAuthTokenError();
  }
  return { userId: token.uid };
}

export const verifyFirebaseAuthToken: AuthTokenVerifier = async (idToken) => {
  try {
    const decodedToken = await getAuth(getFirebaseApp()).verifyIdToken(idToken);
    return accountForVerifiedToken(decodedToken);
  } catch (error) {
    if (error instanceof ApiError || error instanceof InvalidAuthTokenError) {
      throw error;
    }

    const errorCode =
      typeof error === "object" &&
      error !== null &&
      "code" in error &&
      typeof error.code === "string"
        ? error.code
        : undefined;

    if (errorCode?.startsWith("auth/") === true) {
      throw new InvalidAuthTokenError();
    }

    throw new ApiError(
      503,
      "authentication_unavailable",
      "Authentication could not verify the current user.",
    );
  }
};
