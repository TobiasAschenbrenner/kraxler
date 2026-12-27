import type { App } from "firebase-admin/app";
import { expect, it } from "vitest";

import { canDeleteIdentity } from "../src/auth/identity-deletion.js";

const app: App = {
  name: "test",
  options: {
    projectId: "demo-kraxler-phase15",
    credential: { getAccessToken: async () => ({ access_token: "test-only", expires_in: 300 }) },
  },
};

it("checks just Firebase user deletion on the configured project without redirecting credentials", async () => {
  const ok = await canDeleteIdentity(app, async (url, init) => {
    expect(url).toBe("https://cloudresourcemanager.googleapis.com/v1/projects/demo-kraxler-phase15:testIamPermissions");
    expect(init?.method).toBe("POST");
    expect(init?.redirect).toBe("error");
    expect(new Headers(init?.headers).get("Authorization")).toBe("Bearer test-only");
    expect(JSON.parse(String(init?.body))).toEqual({ permissions: ["firebaseauth.users.delete"] });
    return Response.json({ permissions: ["firebaseauth.users.delete"] });
  });
  expect(ok).toBe(true);
});

it("requires an explicit grant even when the permission service returns success", async () => {
  for (const response of [
    Response.json({}),
    Response.json({ permissions: ["firebaseauth.users.get"] }),
    Response.json({ permissions: ["firebaseauth.users.delete"] }, { status: 403 }),
  ]) {
    expect(await canDeleteIdentity(app, async () => response)).toBe(false);
  }
});
