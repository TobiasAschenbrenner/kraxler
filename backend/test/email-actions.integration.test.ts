import { createHash } from "node:crypto";
import request from "supertest";
import { describe, expect, it, vi } from "vitest";

import { app } from "../src/app.js";
import { confirmEmail } from "../src/auth/email-actions.js";
import { environment } from "../src/config/environment.js";

const input = { mode: "verifyEmail", oobCode: "sample-code" };

describe("email action pages", () => {
  it("does not consume, echo or cache a code on GET", async () => {
    const page = await request(app).get("/account/action").query(input);
    expect(page.status).toBe(200);
    expect(page.headers["cache-control"]).toContain("no-store");
    expect(page.headers["referrer-policy"]).toBe("no-referrer");
    expect(page.text).toContain("Kraxler");
    expect(page.headers["content-security-policy"]).toContain("connect-src 'self' https://identitytoolkit.googleapis.com");
    expect(page.headers["content-security-policy"]).toContain("form-action 'none'");
    expect(page.text).not.toContain(input.oobCode);
    for (const asset of ["action.js", "action.css", "mark.png", "terrain.svg"]) {
      expect((await request(app).get("/account/" + asset)).status).toBe(200);
    }
  });

  it("bypasses previously cached account scripts and styles even for existing email links", async () => {
    const page = await request(app).get("/account/action");
    for (const ext of ["js", "css"]) {
      const current = await request(app).get("/account/action." + ext);
      const version = createHash("sha256").update(current.text).digest("hex").slice(0, 16);
      const path = `/account/action.${version}.${ext}`;
      expect(page.text).toContain(`"${path}"`);
      expect(page.text).not.toContain(`"/account/action.${ext}"`);
      const asset = await request(app).get(path);
      expect(asset.status).toBe(200);
      expect(asset.headers["content-type"]).toContain(ext === "js" ? "javascript" : "text/css");
      expect(asset.text).toBe(current.text);
      if (ext === "js") expect(asset.text).toContain("resetPassword");
    }
  });

  it("does not echo credentials on an unknown account path", async () => {
    const response = await request(app).get("/account/unknown").query(input);
    expect(response.status).toBe(404);
    expect(response.text).not.toContain(input.oobCode);
  });

  it("retains only trusted Firebase account recovery parameters", async () => {
    const old = { ...environment };
    try {
      Object.assign(environment, { firebaseProjectId: "demo-kraxler", firebaseWebApiKey: "fixture" });
      const response = await request(app).get("/account/action").query({
        ...input, mode: "recoverEmail", apiKey: "other", continueUrl: "https://example.invalid",
      });
      expect(response.status).toBe(303);
      const { location } = response.headers;
      if (!location) throw new Error("Expected an account recovery redirect");
      const destination = new URL(location);
      expect(destination.origin).toBe("https://demo-kraxler.firebaseapp.com");
      expect(destination.searchParams.get("apiKey")).toBe("fixture");
      expect(destination.searchParams.has("continueUrl")).toBe(false);
    } finally { Object.assign(environment, old); }
  });

  it("rejects malformed, unsupported and mismatched operations before applying a code", async () => {
    const send = vi.fn(async () => Response.json({ requestType: "RECOVER_EMAIL" }));
    expect(await confirmEmail({ ...input, mode: "signIn" }, "key", send)).toBe("invalid");
    expect(await confirmEmail({ ...input, oobCode: "" }, "key", send)).toBe("invalid");
    expect(await confirmEmail(input, undefined, send)).toBe("unavailable");
    expect(send).not.toHaveBeenCalled();
    expect(await confirmEmail(input, "key", send)).toBe("invalid");
    expect(send).toHaveBeenCalledTimes(1);
    expect((await request(app).post("/account/confirm").send({ ...input, apiKey: "injected" })).body)
      .toEqual({ result: "invalid" });
  });

  it.each([
    ["verifyEmail", "VERIFY_EMAIL", "verified"],
    ["verifyAndChangeEmail", "VERIFY_AND_CHANGE_EMAIL", "updated"],
  ])("confirms %s only after Firebase applies it", async (mode, requestType, result) => {
    const send = vi.fn<typeof fetch>()
      .mockResolvedValueOnce(Response.json({ requestType }))
      .mockResolvedValueOnce(Response.json({ email: "private@example.com" }));
    expect(await confirmEmail({ ...input, mode }, "key", send)).toBe(result);
    expect(send.mock.calls.map(([url]) => (url as URL).pathname)).toEqual([
      "/v1/accounts:resetPassword", "/v1/accounts:update",
    ]);
    for (const [, init] of send.mock.calls) {
      expect(init?.method).toBe("POST");
      expect(JSON.parse(String(init?.body))).toEqual({ oobCode: input.oobCode });
    }
  });

  it.each([
    ["EXPIRED_OOB_CODE", "expired"], ["INVALID_OOB_CODE", "invalid"], ["INTERNAL_ERROR", "unavailable"],
  ])("handles %s without a false success", async (message, result) => {
    const failure = () => Response.json({ error: { message } }, { status: 400 });
    expect(await confirmEmail(input, "key", async () => failure())).toBe(result);
    const send = vi.fn<typeof fetch>()
      .mockResolvedValueOnce(Response.json({ requestType: "VERIFY_EMAIL" }))
      .mockResolvedValueOnce(failure());
    expect(await confirmEmail(input, "key", send)).toBe(result);
  });

  it("inspects reset links without applying them or accepting passwords at the server", async () => {
    const reset = { ...input, mode: "resetPassword" };
    const send = vi.fn<typeof fetch>(async () => Response.json({ requestType: "PASSWORD_RESET" }));
    expect(await confirmEmail(reset, "key", send)).toBe("resetReady");
    expect(send).toHaveBeenCalledTimes(1);
    expect(send.mock.calls[0]?.[1]?.body).toBe(JSON.stringify({ oobCode: reset.oobCode }));
    const response = await request(app).post("/account/confirm").send({ ...reset, newPassword: "rejected" });
    expect(response.body).toEqual({ result: "invalid" });
    expect(await confirmEmail(reset, "key", async () => Response.json({ requestType: "VERIFY_EMAIL" }))).toBe("invalid");
  });

  it("treats a network interruption as retryable", async () => {
    expect(await confirmEmail(input, "key", async () => { throw Error("offline"); })).toBe("unavailable");
  });
});
