import type { App } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";

import { getFirebaseApp } from "./auth-token.js";

export interface IdentityDeletion {
  available(): Promise<boolean>;
  remove(uid: string): Promise<void>;
  isAbsent(uid: string): Promise<boolean>;
}

const permission = "firebaseauth.users.delete";

// Check readiness before erasing any data. Firebase still enforces the actual
// permission on deleteUser. Never send the service token through redirects.
export async function canDeleteIdentity(app: App, transport = fetch): Promise<boolean> {
  const { projectId, credential } = app.options;
  if (!projectId || !credential) return false;
  const { access_token } = await credential.getAccessToken();
  const response = await transport(
    `https://cloudresourcemanager.googleapis.com/v1/projects/${encodeURIComponent(projectId)}:testIamPermissions`,
    {
      method: "POST",
      headers: { Authorization: `Bearer ${access_token}`, "Content-Type": "application/json" },
      body: JSON.stringify({ permissions: [permission] }),
      redirect: "error",
      signal: AbortSignal.timeout(8_000),
    },
  );
  if (!response.ok) return false;
  const result = await response.json() as { permissions?: unknown };
  return Array.isArray(result.permissions) && result.permissions.includes(permission);
}

export const firebaseIdentityDeletion: IdentityDeletion = {
  available: async () => canDeleteIdentity(getFirebaseApp()),
  async isAbsent(uid) {
    try {
      await getAuth(getFirebaseApp()).getUser(uid);
      return false;
    } catch (error) {
      // Transport, IAM and configuration failures are never proof of deletion.
      if (error instanceof Error && "code" in error && error.code === "auth/user-not-found") return true;
      throw error;
    }
  },
  async remove(uid) {
    try {
      await getAuth(getFirebaseApp()).deleteUser(uid);
    } catch (error) {
      // Another confirmed request may have finished between verification and deletion.
      if (error instanceof Error && "code" in error && error.code === "auth/user-not-found") return;
      throw error;
    }
  },
};
