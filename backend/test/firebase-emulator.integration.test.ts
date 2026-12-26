import { randomUUID } from "node:crypto";
import { deleteApp, initializeApp } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";
import { MongoMemoryServer } from "mongodb-memory-server-core";
import request from "supertest";
import { expect, it } from "vitest";

import { createApp } from "../src/app.js";
import { firebaseTokenVerifier } from "../src/auth/auth-token.js";
import { connectToDatabase, disconnectFromDatabase } from "../src/database/mongo.js";
import { UserProfileModel } from "../src/modules/profile/profile.model.js";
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
  const reused = await post("signUp", { email: newEmail, password, returnSecureToken: true });
  expect(reused.localId).not.toBe(updated.localId);
  expect((await lookup(reused.idToken)).emailVerified).toBe(false);
  await post("delete", { idToken: reused.idToken });
});

it.skipIf(process.env.KRAXLER_AUTH_EMULATOR !== "1")("rejects stale sign-ins and lets a new account reuse the address", async () => {
  const database = await MongoMemoryServer.create({ binary: { version: "8.2.6" } });
  const previous = process.env.FIREBASE_AUTH_EMULATOR_HOST;
  process.env.FIREBASE_AUTH_EMULATOR_HOST = "127.0.0.1:9515";
  const demo = initializeApp({ projectId: project }, randomUUID());
  try {
    await connectToDatabase(database.getUri());
    const admin = getAuth(demo);
    const email = randomUUID() + "@example.test";
    const password = randomUUID();
    const create = async () => {
      const record = await admin.createUser({ email, password, emailVerified: true });
      const response = await fetch(auth + "signInWithPassword?key=demo", {
        method: "POST", headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ email, password, returnSecureToken: true }),
      });
      const result = await response.json() as { idToken: string; localId: string };
      expect(result.localId).toBe(record.uid);
      return result;
    };
    const app = createApp({ verifyAuthToken: firebaseTokenVerifier(() => admin) });
    const first = await create();
    const put = (token: string) => request(app).put("/api/v1/me/profile").auth(token, { type: "bearer" })
      .send({ displayName: "Example", usesDefaultAvatar: true, avatarBase64: null });
    await put(first.idToken).expect(200);
    await request(app).delete("/api/v1/me/account-data").auth(first.idToken, { type: "bearer" })
      .send({ confirm: true }).expect(200);
    const deleted = await fetch(auth + "delete?key=demo", {
      method: "POST", headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ idToken: first.idToken }),
    });
    expect(deleted.ok).toBe(true);
    const second = await create();
    expect(second.localId).not.toBe(first.localId);
    // The emulator always checks revocation, including for ordinary writes.
    // The integration tests also exercise the write barrier with an accepted token.
    await put(first.idToken).expect(401);
    expect(await UserProfileModel.countDocuments()).toBe(0);
    await put(second.idToken).expect(200);
    expect(await UserProfileModel.countDocuments({ userId: second.localId })).toBe(1);
    await admin.deleteUser(second.localId);
  } finally {
    await deleteApp(demo);
    if (previous === undefined) delete process.env.FIREBASE_AUTH_EMULATOR_HOST;
    else process.env.FIREBASE_AUTH_EMULATOR_HOST = previous;
    await disconnectFromDatabase();
    await database.stop();
  }
});
