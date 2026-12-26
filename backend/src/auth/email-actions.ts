import { Router, json, static as serveStatic } from "express";
import helmet from "helmet";
import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { z } from "zod";

import { configuredDeliveryRouter } from "./email-delivery.js";
import { environment } from "../config/environment.js";

const assets = fileURLToPath(new URL("../../public/account/", import.meta.url));
const action = z.object({
  mode: z.enum(["verifyEmail", "verifyAndChangeEmail", "resetPassword"]),
  oobCode: z.string().min(1).max(2048).regex(/^[A-Za-z0-9_-]+$/),
}).strict();

type Result = "resetReady" | "verified" | "updated" | "expired" | "invalid" | "unavailable";

// Use the project's configured Firebase endpoint, never a key or host from the link.
export async function confirmEmail(
  input: unknown,
  apiKey: string | undefined,
  transport = fetch,
): Promise<Result> {
  const parsed = action.safeParse(input);
  if (!parsed.success) return "invalid";
  if (!apiKey) return "unavailable";
  const { mode, oobCode } = parsed.data;

  const request = async (method: "resetPassword" | "update") => {
    const url = new URL("https://identitytoolkit.googleapis.com/v1/accounts:" + method);
    url.searchParams.set("key", apiKey);
    const response = await transport(url, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ oobCode }),
      redirect: "error",
      signal: AbortSignal.timeout(10_000),
    });
    const data = await response.json() as { requestType?: string; error?: { message?: string } };
    if (!response.ok || data.error) throw new Error(data.error?.message);
    return data;
  };

  try {
    // Firebase's code inspection endpoint is named resetPassword. Without a
    // newPassword it only checks the code and reports its operation.
    const { requestType } = await request("resetPassword");
    // Only inspect a reset link here. The browser sends the new password
    // directly to Firebase when the user explicitly submits the form.
    if (mode === "resetPassword") return requestType === "PASSWORD_RESET" ? "resetReady" : "invalid";
    const registering = mode === "verifyEmail";
    if (requestType !== (registering ? "VERIFY_EMAIL" : "VERIFY_AND_CHANGE_EMAIL")) return "invalid";
    await request("update");
    return registering ? "verified" : "updated";
  } catch (error) {
    switch (error instanceof Error ? error.message : "") {
      case "EXPIRED_OOB_CODE": return "expired";
      case "INVALID_OOB_CODE":
      case "EMAIL_EXISTS":
      case "USER_DISABLED":
      case "USER_NOT_FOUND": return "invalid";
      default: return "unavailable";
    }
  }
}

export function createEmailActionRouter() {
  const router = Router();
  router.use((_request, response, next) => {
    response.set("Cache-Control", "no-store");
    response.set("Referrer-Policy", "no-referrer");
    next();
  });

  router.use(configuredDeliveryRouter());

  // The host can cache JS and CSS for a week even when the HTML is no-store.
  // Change each asset URL with its contents so old clients load matching files.
  let page = readFileSync(join(assets, "action.html"), "utf8");
  for (const extension of ["js", "css"]) {
    const filename = "action." + extension;
    const content = readFileSync(join(assets, filename));
    const version = createHash("sha256").update(content).digest("hex").slice(0, 16);
    const path = `/action.${version}.${extension}`;
    page = page.replace("/account/" + filename, "/account" + path);
    router.get(path, (_request, response) => {
      response.type(extension).send(content);
    });
  }

  // Firebase uses one handler URL for all templates. Leave unrelated actions
  // on the trusted Firebase page, without forwarding arbitrary return URLs.
  const pagePolicy = helmet.contentSecurityPolicy({
    directives: {
      "connect-src": ["'self'", "https://identitytoolkit.googleapis.com"],
      "form-action": ["'none'"],
      "frame-ancestors": ["'none'"],
    },
  });
  router.get(["/action", "/action.html"], pagePolicy, (request, response) => {
    const { mode, oobCode } = request.query;
    const { firebaseProjectId, firebaseWebApiKey } = environment;
    if (typeof mode === "string" && ["recoverEmail", "revertSecondFactorAddition", "signIn"].includes(mode)
        && typeof oobCode === "string" && /^[A-Za-z0-9_-]{1,2048}$/.test(oobCode)
        && firebaseProjectId && /^[a-z0-9-]+$/.test(firebaseProjectId) && firebaseWebApiKey) {
      const url = new URL(`https://${firebaseProjectId}.firebaseapp.com/__/auth/action`);
      url.search = new URLSearchParams({ mode, oobCode, apiKey: firebaseWebApiKey }).toString();
      response.redirect(303, url.href);
      return;
    }
    response.type("html").send(page);
  });

  router.post("/confirm", json({ limit: "4kb" }), async (request, response) => {
    const result = await confirmEmail(request.body, environment.firebaseWebApiKey);
    if (result === "resetReady") {
      // Firebase's public web app identifier, never the service-account key.
      response.json({ result, webKey: environment.firebaseWebApiKey });
      return;
    }
    response.status(result === "unavailable" ? 503 : 200).json({ result });
  });

  router.use(serveStatic(assets, { index: false, redirect: false }));
  // Don't pass malformed action URLs on to the general logger or 404 echo.
  router.use((_request, response) => { response.sendStatus(404); });
  return router;
}
