import { Router, type RequestHandler } from "express";

import type { IdentityDeletion } from "../../auth/identity-deletion.js";
import { readCloudinaryConfig } from "../../config/cloudinary.js";
import { cleanAvatar } from "../profile/avatar-image.js";
import { databaseIsReady } from "../../database/mongo.js";

export const healthRouter = Router();

healthRouter.get("/health", (_request, response) => {
  response.json({
    status: "ok",
    timestamp: new Date().toISOString(),
    uptimeSeconds: Math.floor(process.uptime()),
  });
});

// Exercise the installed native codec once per process. No network request,
// user photo or Cloudinary upload is needed to verify the deployment.
let photoProbe: Promise<boolean> | undefined;
async function canProcessPhotos() {
  if (!readCloudinaryConfig()) return false;
  const { default: sharp } = await import("sharp");
  const sample = await sharp({ create: { width: 256, height: 256, channels: 3, background: "white" } })
    .jpeg().toBuffer();
  await cleanAvatar(sample);
  return true;
}

healthRouter.get("/ready", async (_request, response) => {
  photoProbe ??= canProcessPhotos().catch(() => false);
  response.set("Cache-Control", "no-store");
  response.set("Kraxler-Profile-Photos", await photoProbe ? "protected" : "unavailable");
  const ready = databaseIsReady();

  response.status(ready ? 200 : 503).json({
    status: ready ? "ready" : "not_ready",
    dependencies: {
      database: ready ? "up" : "down",
    },
    timestamp: new Date().toISOString(),
  });
});

// Check deployment readiness without touching a user. Coalesce probes and keep
// the result for a minute. Actual deletion always checks permissions afresh.
export function accountDeletionReadiness(identity?: IdentityDeletion): RequestHandler {
  let expires = 0;
  let probe: Promise<boolean> | undefined;
  return async (_request, response) => {
    if (!probe || Date.now() >= expires) {
      expires = Date.now() + 60_000;
      probe = identity?.available().catch(() => false) ?? Promise.resolve(false);
    }
    const ready = await probe && databaseIsReady();
    response.set("Cache-Control", "no-store");
    response.set("Kraxler-Account-Deletion", "identity-first");
    response.status(ready ? 200 : 503).json({ status: ready ? "ready" : "not_ready" });
  };
}
