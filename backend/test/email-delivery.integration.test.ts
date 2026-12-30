import { readFileSync } from "node:fs";
import { runInNewContext } from "node:vm";
import express from "express";
import { randomUUID } from "node:crypto";
import { deleteApp, initializeApp } from "firebase-admin/app";
import { type Auth, getAuth } from "firebase-admin/auth";
import request from "supertest";
import { afterEach, describe, expect, it, vi } from "vitest";

import { confirmEmail } from "../src/auth/email-actions.js";
import { configuredDeliveryRouter, createDeliveryRouter } from "../src/auth/email-delivery.js";
import { createResendSender } from "../src/auth/verification-email.js";
import { errorHandler } from "../src/middleware/error-handler.js";

const origin = "https://kraxler.example";
const current = "climber@example.test";
const other = "next@example.test";
const sample = (mode = "verifyEmail") =>
  "https://project.firebaseapp.com/__/auth/action?mode=" + mode + "&oobCode=valid-code&apiKey=hidden";

function fixture(verified = false) {
  const account = { uid: "first", email: current, emailVerified: verified, disabled: false };
  const claims = {
    uid: account.uid, email: current, email_verified: verified, auth_time: Math.floor(Date.now() / 1000),
    firebase: { sign_in_provider: "password" },
  };
  const auth = {
    verifyIdToken: vi.fn(async () => claims),
    getUser: vi.fn(async () => account),
    getUserByEmail: vi.fn(async () => ({ ...account, providerData: [{ providerId: "password" }] })),
    generatePasswordResetLink: vi.fn(async () => sample("resetPassword")),
    generateEmailVerificationLink: vi.fn(async () => sample()),
    generateVerifyAndChangeEmailLink: vi.fn(async () => sample("verifyAndChangeEmail")),
  };
  const send = vi.fn(async () => {});
  const app = express().use("/account", createDeliveryRouter(auth as unknown as Auth, send)).use(errorHandler);
  const post = (body: object = {}) => request(app).post("/account/send").set("Authorization", "Bearer fixture").send(body);
  return { app, auth, claims, account, send, post };
}

afterEach(() => {
  vi.unstubAllEnvs();
  vi.useRealTimers();
});

describe("branded delivery", () => {
  it.each([
    ["?mode=verifyEmail&oobCode=legacy", "", "verifyEmail", "legacy"],
    ["?source=inbox", "#mode=verifyAndChangeEmail&oobCode=changed", "verifyAndChangeEmail", "changed"],
  ])("removes codes from browser history and posts only the intended action for %s", async (search, hash, mode, oobCode) => {
    const script = readFileSync(new URL("../public/account/action.js", import.meta.url), "utf8");
    const replaceState = vi.fn();
    const fetch = vi.fn(async () => Response.json({ result: "verified" }));
    const element = { addEventListener() {}, setAttribute() {}, classList: { toggle() {} } };
    await runInNewContext(script, {
      URLSearchParams, AbortSignal, fetch, history: { replaceState },
      location: { search, hash, pathname: "/account/action" },
      document: { querySelector: () => element },
    });
    expect(replaceState).toHaveBeenCalledWith(null, "", "/account/action");
    expect(replaceState).toHaveBeenCalledBefore(fetch);
    expect(fetch).toHaveBeenCalledExactlyOnceWith("/account/confirm", expect.objectContaining({
      method: "POST", body: JSON.stringify({ mode, oobCode }), redirect: "error", credentials: "omit",
    }));
  });

  it("uses managed delivery until enabled and rejects a partial setup", async () => {
    vi.stubEnv("RESEND_API_KEY", "");
    const app = express().use("/account", configuredDeliveryRouter());
    const answer = await request(app).post("/account/send").send({});
    expect(answer.status).toBe(200);
    expect(answer.body).toEqual({ provider: "firebase" });
    vi.stubEnv("RESEND_API_KEY", "fake");
    vi.stubEnv("KRAXLER_EMAIL_ORIGIN", "");
    expect(configuredDeliveryRouter).toThrow();
  });

  it("returns the same response for missing, disabled, provider-only and throttled accounts", async () => {
    const { app, auth, account, send } = fixture(true);
    const reset = (email: string) => request(app).post("/account/password-reset").send({ email });
    auth.getUserByEmail.mockRejectedValueOnce({ code: "auth/user-not-found" })
      .mockResolvedValueOnce({ ...account, disabled: true, providerData: [{ providerId: "password" }] })
      .mockResolvedValueOnce({ ...account, providerData: [{ providerId: "apple.com" }] });
    for (const address of ["unknown@example.test", "disabled@example.test", other, current, current.toUpperCase()]) {
      const result = await reset(address);
      expect(result.status).toBe(202);
      expect(result.text).toBe("");
      expect(result.headers["cache-control"]).toContain("no-store");
    }
    expect(auth.getUserByEmail).toHaveBeenCalledTimes(4);
    expect(auth.generatePasswordResetLink).toHaveBeenCalledExactlyOnceWith(current);
    expect(send).toHaveBeenCalledExactlyOnceWith(current, "resetPassword", sample("resetPassword"));
  });

  it("does not accept reset overrides, malformed addresses or passwords", async () => {
    const { app, auth } = fixture();
    for (const body of [{ email: "@" }, { email: current, to: other }, { email: current, newPassword: "secret" }]) {
      expect((await request(app).post("/account/password-reset").send(body)).status).toBe(400);
    }
    expect(auth.getUserByEmail).not.toHaveBeenCalled();
  });

  it("reserves capacity for verification independently of public resets", async () => {
    const { app, auth, post, send } = fixture();
    vi.useFakeTimers({ toFake: ["Date"] });
    const base = Date.now();
    for (let n = 0; n < 31; n++) {
      vi.setSystemTime(base - base % 86_400_000 + n * 61_000);
      const email = n + "@example.test";
      auth.getUserByEmail.mockResolvedValueOnce({
        uid: String(n), email, emailVerified: true, disabled: false, providerData: [{ providerId: "password" }],
      });
      expect((await request(app).post("/account/password-reset").send({ email })).status).toBe(202);
    }
    expect(send).toHaveBeenCalledTimes(30);
    expect((await post()).status).toBe(204);
  });

  it("requires a current password session and forbids recipient or content overrides", async () => {
    const { app, post, auth, send, claims, account } = fixture();
    expect((await request(app).post("/account/send").send({})).status).toBe(401);
    expect((await post({ to: other, html: "spoof" })).status).toBe(400);
    expect((await post({ newEmail: "bad" })).status).toBe(400);
    expect((await post({ newEmail: other })).status).toBe(403);
    claims.firebase.sign_in_provider = "apple.com";
    expect((await post()).status).toBe(401);
    claims.firebase.sign_in_provider = "password";
    account.email = other;
    expect((await post()).status).toBe(401);
    account.email = current;
    auth.verifyIdToken.mockRejectedValueOnce({ code: "auth/id-token-revoked" });
    expect((await post()).status).toBe(401);
    expect(send).not.toHaveBeenCalled();
    expect(auth.generateEmailVerificationLink).not.toHaveBeenCalled();
  });

  it("sends once to the authenticated address even on simultaneous requests", async () => {
    const { auth, send, post } = fixture();
    const results = await Promise.all([post(), post()]);
    expect(results.map(x => x.status).sort()).toEqual([204, 429]);
    for (const result of results) {
      expect(result.headers["cache-control"]).toContain("no-store");
      expect(result.text).not.toContain("valid-code");
    }
    expect(auth.verifyIdToken).toHaveBeenCalledWith("fixture", true);
    expect(auth.generateEmailVerificationLink).toHaveBeenCalledTimes(1);
    expect(send).toHaveBeenCalledWith(current, "verifyEmail", sample());
  });

  it("sends a change link for an active verified session even hours after sign-in", async () => {
    const { auth, claims, send, post } = fixture(true);
    claims.auth_time -= 3600;
    expect((await post()).status).toBe(403);
    expect((await post({ newEmail: current.toUpperCase() })).status).toBe(400);
    expect((await post({ newEmail: other })).status).toBe(204);
    expect(auth.verifyIdToken).toHaveBeenCalledWith("fixture", true);
    expect(auth.generateVerifyAndChangeEmailLink).toHaveBeenCalledExactlyOnceWith(current, other);
    expect(send).toHaveBeenCalledExactlyOnceWith(other, "verifyAndChangeEmail", sample("verifyAndChangeEmail"));
    expect((await post({ newEmail: other })).status).toBe(429);
  });

  it("rejects invalid sessions before generating an address change link", async () => {
    const { auth, claims, account, send, post } = fixture(true);
    const change = () => post({ newEmail: other });
    for (const code of ["auth/id-token-revoked", "auth/id-token-expired"]) {
      auth.verifyIdToken.mockRejectedValueOnce({ code });
      expect((await change()).status).toBe(401);
    }
    const now = claims.auth_time;
    for (const time of [0, NaN, now + 300]) {
      claims.auth_time = time;
      expect((await change()).status).toBe(401);
    }
    claims.auth_time = now;
    account.disabled = true;
    expect((await change()).status).toBe(401);
    account.disabled = false;
    claims.firebase.sign_in_provider = "google.com";
    expect((await change()).status).toBe(401);
    expect(auth.generateVerifyAndChangeEmailLink).not.toHaveBeenCalled();
    expect(send).not.toHaveBeenCalled();
  });

  it("keeps the send budget below free limits and restores it on the next UTC day", async () => {
    const { claims, account, post, send } = fixture();
    vi.useFakeTimers({ toFake: ["Date"] });
    const base = Date.parse("2026-01-03T08:00:00Z");
    for (let i = 0; i < 90; i++) {
      vi.setSystemTime(base + i * 31_000);
      const n = Math.floor(i / 5);
      claims.uid = account.uid = "user-" + n;
      claims.email = account.email = n + "@example.test";
      expect((await post()).status).toBe(204);
      if (i === 4) {
        vi.setSystemTime(base + i * 31_000 + 30_000);
        expect((await post()).status).toBe(429);
      }
    }
    claims.uid = account.uid = "another";
    claims.email = account.email = other;
    expect((await post()).status).toBe(429);
    expect(send).toHaveBeenCalledTimes(90);
    vi.setSystemTime(base + 86_400_000);
    expect((await post()).status).toBe(204);
  });

  it.each([
    ["resetPassword", "Reset your Kraxler password", "Reset password"],
    ["verifyEmail", "Verify your Kraxler email", "Verify email"],
    ["verifyAndChangeEmail", "Confirm your new email", "Confirm new email"],
  ] as const)("renders %s with a trusted, untracked link and a plain-text alternative", async (mode, subject, button) => {
    const transport = vi.fn<typeof fetch>(async () => Response.json({ id: "accepted" }));
    await createResendSender("fake", origin, transport)(current, mode, sample(mode));
    const [url, options] = transport.mock.calls[0]!;
    expect(url).toBe("https://api.resend.com/emails");
    expect(options?.redirect).toBe("error");
    expect(options?.headers).toMatchObject({ Authorization: "Bearer fake" });
    const message = JSON.parse(String(options?.body));
    expect(message).toMatchObject({ from: "Kraxler <accounts@auth.kraxler.app>", to: [current], subject });
    expect(message.html).toContain(button);
    expect(message.html).toContain(origin + "/account/mark.png");
    expect(message.html).toContain(origin + "/account/action#mode=" + mode + "&amp;oobCode=valid-code");
    expect(message.text).toContain(origin + "/account/action#mode=" + mode + "&oobCode=valid-code");
    expect(options?.body).not.toMatch(/hidden|firebaseapp|{{|fake/);
  });

  it("rejects untrusted origins, mismatched actions and ambiguous delivery", async () => {
    const transport = vi.fn<typeof fetch>();
    for (const bad of ["http://localhost", origin + "/x", origin + "?query", "https://user@example.com"]) {
      expect(() => createResendSender("fake", bad, transport)).toThrow();
    }
    const send = createResendSender("fake", origin, transport);
    await expect(send(current, "verifyEmail", sample("verifyAndChangeEmail"))).rejects.toThrow();
    await expect(send(current, "verifyEmail", sample().replace("valid-code", "a%22x"))).rejects.toThrow();
    expect(transport).not.toHaveBeenCalled();
    transport.mockResolvedValueOnce(Response.json({}, { status: 429 }));
    await expect(send(current, "verifyEmail", sample())).rejects.toMatchObject({ statusCode: 429 });
    transport.mockResolvedValueOnce(Response.json({}));
    await expect(send(current, "verifyEmail", sample())).rejects.toThrow();
    const f = fixture();
    f.send.mockRejectedValueOnce(new Error("provider text with an action code"));
    const failed = await f.post();
    expect(failed.status).toBe(503);
    expect(failed.text).not.toContain("action code");
  });
});

it.skipIf(process.env.KRAXLER_AUTH_EMULATOR !== "1")("uses all three branded links with real local Firebase codes", async () => {
  const host = "127.0.0.1:9515";
  vi.stubEnv("FIREBASE_AUTH_EMULATOR_HOST", host);
  const firebase = initializeApp({ projectId: "demo-kraxler-phase15" }, randomUUID());
  try {
    const auth = getAuth(firebase);
    const transport = vi.fn<typeof fetch>(async () => Response.json({ id: "captured" }));
    const app = express().use("/account", createDeliveryRouter(auth, createResendSender("fake", origin, transport))).use(errorHandler);
    const local: typeof fetch = (url, init) => {
      if (!(url instanceof URL) || url.hostname !== "identitytoolkit.googleapis.com") throw Error("Unexpected origin");
      return fetch("http://" + host + "/" + url.hostname + url.pathname + url.search, init);
    };
    const password = randomUUID();
    const original = randomUUID() + "@example.test";
    const updated = "new-" + original;
    const login = async (method: string, email: string, secret = password, status = 200) => {
      const response = await local(new URL("https://identitytoolkit.googleapis.com/v1/accounts:" + method + "?key=demo"), {
        method: "POST", headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ email, password: secret, returnSecureToken: true }),
      });
      expect(response.status).toBe(status);
      return response.json();
    };
    const registered = await login("signUp", original);
    const check = async (idToken: string, newEmail?: string) => {
      const response = await request(app).post("/account/send").set("Authorization", "Bearer " + idToken)
        .send(newEmail ? { newEmail } : {});
      expect(response.status, response.text).toBe(204);
      const message = JSON.parse(String(transport.mock.calls.at(-1)?.[1]?.body));
      expect(message.to).toEqual([newEmail ?? original]);
      const link = new URL(message.html.match(/href="([^"]+)"/)[1].replaceAll("&amp;", "&"));
      expect(link.origin + link.pathname).toBe(origin + "/account/action");
      expect(link.search).toBe("");
      const action = Object.fromEntries(new URLSearchParams(link.hash.slice(1)));
      expect(await confirmEmail(action, "demo", local)).toBe(newEmail ? "updated" : "verified");
      expect(await confirmEmail(action, "demo", local)).toBe("invalid");
    };
    await check(registered.idToken);
    const confirmed = await login("signInWithPassword", original);
    // A different operation and recipient must work immediately after registration.
    await check(confirmed.idToken, updated);
    const changed = await login("signInWithPassword", updated);
    expect(changed.localId).toBe(registered.localId);
    expect(transport).toHaveBeenCalledTimes(2);
    const reset = await request(app).post("/account/password-reset").send({ email: updated });
    expect(reset.status).toBe(202);
    await vi.waitFor(() => expect(transport).toHaveBeenCalledTimes(3), { timeout: 5000 });
    const message = JSON.parse(String(transport.mock.calls.at(-1)?.[1]?.body));
    expect(message.to).toEqual([updated]);
    const link = new URL(message.html.match(/href="([^"]+)"/)[1].replaceAll("&amp;", "&"));
    const action = Object.fromEntries(new URLSearchParams(link.hash.slice(1)));
    expect(await confirmEmail({ ...action, mode: "verifyEmail" }, "demo", local)).toBe("invalid");
    expect(await confirmEmail(action, "demo", local)).toBe("resetReady");
    expect(await confirmEmail(action, "demo", local)).toBe("resetReady");
    await login("signInWithPassword", updated);
    const newPassword = randomUUID();
    const response = await local(new URL("https://identitytoolkit.googleapis.com/v1/accounts:resetPassword?key=demo"), {
      method: "POST", headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ oobCode: action.oobCode, newPassword }),
    });
    expect(response.ok).toBe(true);
    expect(await response.json()).toMatchObject({ requestType: "PASSWORD_RESET" });
    expect(await confirmEmail(action, "demo", local)).toBe("invalid");
    await login("signInWithPassword", updated, password, 400);
    expect((await login("signInWithPassword", updated, newPassword)).localId).toBe(registered.localId);
    await auth.deleteUser(registered.localId);
  } finally { await deleteApp(firebase); }
});
