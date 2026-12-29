import { Writable } from "node:stream";

import express from "express";
import request from "supertest";
import { describe, expect, it } from "vitest";

import { createRequestLogger } from "../src/middleware/request-logger.js";

describe("HTTP request logging", () => {
  it.each([
    ["/search?q=private-search", "/search", 200],
    ["/areas?bbox=11,41,12,42", "/areas", 200],
    ["/routes/private-id", "/routes/:id", 503],
    ["/unknown/private-path", "unmatched", 404],
  ] as const)("logs only the matched route and operational metadata for %s", async (path, route, status) => {
    const chunks: string[] = [];
    const destination = new Writable({
      write(chunk: Buffer, _encoding, callback) {
        chunks.push(chunk.toString());
        callback();
      },
    });
    const app = express();
    app.use(createRequestLogger(destination));
    const router = express.Router();
    router.get("/search", (_req, res) => res.sendStatus(200));
    router.get("/areas", (_req, res) => res.sendStatus(200));
    router.get("/routes/:id", (_req, res) => {
      res.setHeader("Set-Cookie", "session=private-cookie");
      res.sendStatus(503);
    });
    app.use("/api/v1", router);
    await request(app).get("/api/v1" + path)
      .set("Authorization", "Bearer private-token")
      .set("Cookie", "session=private-session")
      .set("Referer", "https://example.test/private-link")
      .set("X-Forwarded-For", "192.0.2.1")
      .expect(status);

    const output = chunks.join("");
    expect(output).not.toMatch(/private-|11,41,12,42|192\.0\.2\.1|remoteAddress|127\.0\.0\.1|::1/);
    const entry = JSON.parse(output);
    expect(entry.req).toEqual({ id: expect.anything(), method: "GET" });
    expect(entry.res).toEqual({ statusCode: status, route });
    expect(entry.responseTime).toEqual(expect.any(Number));
  });
});
