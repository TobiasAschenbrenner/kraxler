import { randomUUID } from "node:crypto";
import { expect, it } from "vitest";

import { confirmEmail } from "../src/auth/email-actions.js";

// Opt in explicitly. This test never uses the app's project or the live network.
const host = "http://127.0.0.1:9515";
const project = "demo-kraxler-phase15";
const auth = host + "/identitytoolkit.googleapis.com/v1/accounts:";
const localTransport: typeof fetch = (url, init) => {
  if (!(url instanceof URL) || url.hostname !== "identitytoolkit.googleapis.com") throw Error("Unexpected origin");
  return fetch(host + "/" + url.hostname + url.pathname + url.search, init);
};

it.skipIf(process.env.KRAXLER_AUTH_EMULATOR !== "1")("verifies registration, resend, reuse and a new sign-in address", async () => {
  const email = randomUUID() + "@example.test";
  const newEmail = "new-" + email;
  const password = randomUUID();
  const post = async (operation: string, body: object) => {
    const response = await fetch(auth + operation + "?key=demo", {
      method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body),
    });
    expect(response.ok, operation).toBe(true);
    return response.json();
  };
  const lastLink = async (type: string) => {
    const response = await fetch(host + "/emulator/v1/projects/" + project + "/oobCodes");
    const { oobCodes } = await response.json() as { oobCodes: { email: string; oobLink: string; requestType: string }[] };
    const chosen = oobCodes.filter(code => [email, newEmail].includes(code.email) && code.requestType === type).at(-1);
    if (!chosen) throw Error("Missing emulator link for " + type);
    const query = new URL(chosen.oobLink).searchParams;
    return { mode: query.get("mode"), oobCode: query.get("oobCode") };
  };
  const signIn = (address: string) => post("signInWithPassword", { email: address, password, returnSecureToken: true });
  const created = await post("signUp", { email, password, returnSecureToken: true });
  const lookup = async (idToken: string) => (await post("lookup", { idToken })).users[0];
  expect((await lookup(created.idToken)).emailVerified).toBe(false);
  const verify = { requestType: "VERIFY_EMAIL", idToken: created.idToken };
  await post("sendOobCode", verify);
  const first = await lastLink(verify.requestType);
  await post("sendOobCode", verify);
  const next = await lastLink(verify.requestType);
  expect(next.oobCode).not.toEqual(first.oobCode);
  expect(await confirmEmail(next, "demo", localTransport)).toBe("verified");
  expect(await confirmEmail(next, "demo", localTransport)).toBe("invalid");
  const signedIn = await signIn(email);
  expect((await lookup(signedIn.idToken)).emailVerified).toBe(true);
  const requestType = "VERIFY_AND_CHANGE_EMAIL";
  await post("sendOobCode", { requestType, idToken: signedIn.idToken, newEmail });
  expect((await signIn(email)).localId).toBe(created.localId);
  const change = await lastLink(requestType);
  expect(await confirmEmail(change, "demo", localTransport)).toBe("updated");
  const updated = await signIn(newEmail);
  expect(updated.localId).toBe(created.localId);
  const user = await lookup(updated.idToken);
  expect(user.emailVerified).toBe(true);
  expect(user.email).toBe(newEmail);
  const previous = await fetch(auth + "signInWithPassword?key=demo", {
    method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ email, password }),
  });
  expect(previous.status).toBe(400);
  await post("delete", { idToken: updated.idToken });
});
