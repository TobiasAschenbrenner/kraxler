import { Router, json } from "express";
import { getAuth, type Auth } from "firebase-admin/auth";
import { z } from "zod";

import { environment } from "../config/environment.js";
import { ApiError } from "../errors/api-error.js";
import { getFirebaseApp } from "./auth-token.js";
import { createResendSender, type EmailMode } from "./verification-email.js";

type VerificationAuth = Pick<Auth, "verifyIdToken" | "getUser" |
  "generateEmailVerificationLink" | "generateVerifyAndChangeEmailLink">;
type SendEmail = (to: string, mode: EmailMode, link: string) => Promise<void>;
const body = z.object({ newEmail: z.email().max(254).optional() }).strict();

// Leave headroom below Resend Free's 100/day and 3,000/month. These local
// safeguards reset on a process restart. The provider enforces the hard limits.
function createAllowance() {
  let day = -1;
  let attempts = 0;
  const recent = new Map<string, { last: number; count: number }>();
  return (uid: string, to: string, mode: EmailMode) => {
    const now = Date.now();
    const today = Math.floor(now / 86_400_000);
    if (day !== today) {
      day = today;
      attempts = 0;
      recent.clear();
    }
    // A just-verified user may immediately request a change to a new address.
    const keys = [mode + ":" + uid, "email:" + to.toLowerCase()];
    const limited = keys.some(key => {
      const entry = recent.get(key);
      return entry && (now - entry.last < 30_000 || entry.count >= 5);
    });
    if (attempts >= 90 || limited) {
      throw new ApiError(429, "throttled", "Please try again later.");
    }
    // Reserve synchronously before generating a link, including concurrent requests.
    for (const key of keys) recent.set(key, { last: now, count: (recent.get(key)?.count ?? 0) + 1 });
    attempts++;
  };
}

export function createDeliveryRouter(auth: VerificationAuth, send: SendEmail) {
  const router = Router();
  const reserve = createAllowance();
  router.post("/send", json({ limit: "1kb" }), async (req, res) => {
    res.set("Cache-Control", "no-store");
    const token = /^Bearer (\S+)$/i.exec(req.header("authorization") ?? "")?.[1];
    const invalidSession = new ApiError(401, "invalid_session", "Please sign in again.");
    if (!token) throw invalidSession;
    const input = body.safeParse(req.body);
    if (!input.success) throw new ApiError(400, "invalid_email", "Check the email address.");
    const { newEmail } = input.data;

    try {
      // Registration is the only operation allowed before verification. Never
      // relax the verified-user requirement for profile and climbing data.
      const claims = await auth.verifyIdToken(token, true);
      if (claims.firebase.sign_in_provider !== "password" || !claims.email) throw invalidSession;
      const user = await auth.getUser(claims.uid);
      if (user.disabled || !user.email || user.email !== claims.email ||
          user.emailVerified !== claims.email_verified) throw invalidSession;
      if (user.emailVerified !== (newEmail !== undefined)) {
        throw new ApiError(403, "invalid_operation", "Check your account status.");
      }
      if (newEmail) {
        const age = Math.floor(Date.now() / 1000) - claims.auth_time;
        if (!Number.isFinite(age) || age < -60 || age > 300) {
          throw new ApiError(403, "recent_login", "Please confirm your password.");
        }
        if (newEmail.toLowerCase() === user.email.toLowerCase()) {
          throw new ApiError(400, "invalid_email", "Choose another email address.");
        }
      }

      reserve(claims.uid, newEmail ?? user.email, newEmail ? "verifyAndChangeEmail" : "verifyEmail");
      if (newEmail) {
        const link = await auth.generateVerifyAndChangeEmailLink(user.email, newEmail);
        await send(newEmail, "verifyAndChangeEmail", link);
      } else {
        const link = await auth.generateEmailVerificationLink(user.email);
        await send(user.email, "verifyEmail", link);
      }
      res.sendStatus(204);
    } catch (error) {
      if (error instanceof ApiError) throw error;
      const code = error && typeof error === "object" && "code" in error ? error.code : undefined;
      switch (code) {
        case "auth/argument-error":
        case "auth/invalid-id-token":
        case "auth/id-token-expired":
        case "auth/id-token-revoked":
        case "auth/user-disabled":
        case "auth/user-not-found": throw invalidSession;
        case "auth/email-already-exists": throw new ApiError(409, "duplicate_email", "Choose another email address.");
        case "auth/invalid-email": throw new ApiError(400, "invalid_email", "Check the email address.");
        case "auth/too-many-requests": throw new ApiError(429, "throttled", "Please try again later.");
        default: throw new ApiError(503, "delivery_unavailable", "Please try again later.");
      }
    }
  });
  return router;
}

// Missing configuration deliberately keeps the existing Firebase sender.
// Once enabled, a failed or uncertain send must never trigger a second email.
export function configuredDeliveryRouter() {
  const apiKey = process.env.RESEND_API_KEY?.trim();
  if (!apiKey) {
    return Router().post("/send", (_req, res) => {
      res.set("Cache-Control", "no-store").json({ provider: "firebase" });
    });
  }
  const origin = process.env.KRAXLER_EMAIL_ORIGIN?.trim();
  if (!origin || !environment.firebaseWebApiKey || !environment.firebaseProjectId ||
      process.env.FIREBASE_AUTH_EMULATOR_HOST) {
    throw new Error("Resend needs a configured HTTPS origin and a non-emulated Firebase project.");
  }
  return createDeliveryRouter(getAuth(getFirebaseApp()), createResendSender(apiKey, origin));
}
