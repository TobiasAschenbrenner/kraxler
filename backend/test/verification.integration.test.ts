import request from "supertest";
import { describe, expect, it } from "vitest";

import { createApp } from "../src/app.js";
import { accountForVerifiedToken, InvalidAuthTokenError } from "../src/auth/auth-token.js";

const claims = (provider: string, verified?: boolean) => ({
  uid: "fixture",
  firebase: { sign_in_provider: provider, identities: {} },
  ...(verified === undefined ? {} : { email_verified: verified }),
});

describe("Kraxler account access", () => {
  it.each(["apple.com", "google.com"])("accepts %s without an extra step", provider => {
    expect(accountForVerifiedToken(claims(provider))).toEqual({ userId: "fixture" });
  });

  it("accepts confirmed passwords and refuses unsupported providers", () => {
    expect(accountForVerifiedToken(claims("password", true))).toEqual({ userId: "fixture" });
    expect(() => accountForVerifiedToken(claims("anonymous", true))).toThrow(InvalidAuthTokenError);
    expect(() => accountForVerifiedToken(claims("password"))).toThrow(/Verify your email/);
  });

  it.each([
    ["get", "/me/profile"], ["put", "/me/profile"], ["get", "/me/routes"],
    ["get", "/me/routes/route"], ["put", "/me/routes/route"],
  ] as const)("blocks unverified %s %s before data access", async (method, path) => {
    const app = createApp({ verifyAuthToken: async () => accountForVerifiedToken(claims("password", false)) });
    const result = await request(app)[method]("/api/v1" + path).set("Authorization", "Bearer fixture");
    expect(result.status).toBe(403);
    expect(result.body.error.code).toBe("email_verification_required");
  });
});
