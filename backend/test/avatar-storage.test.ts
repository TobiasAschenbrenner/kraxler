import sharp from "sharp";
import { Writable } from "node:stream";
import { describe, expect, it, vi } from "vitest";

import { readCloudinaryConfig } from "../src/config/cloudinary.js";
import { createAvatarAllowance } from "../src/modules/profile/avatar-image.js";
import { createAvatarStorage, type CloudinaryTransport } from "../src/modules/profile/avatar-storage.js";

const config = { cloudName: "kraxler-test", apiKey: "12345", apiSecret: "test-only-secret", avatarFolder: "kraxler/test/avatars" };
const square = (width = 256, height = 256) => sharp({ create: { width, height, channels: 3, background: "blue" } });
const image = await square().withExif({ IFD0: { Artist: "test-photo-owner" } }).jpeg().toBuffer();

describe("Cloudinary avatar storage", () => {
  it("accepts only complete server-side credentials", () => {
    expect(readCloudinaryConfig({})).toBeUndefined();
    expect(() => readCloudinaryConfig({ CLOUDINARY_CLOUD_NAME: "kraxler" })).toThrow();
    expect(() => readCloudinaryConfig({ CLOUDINARY_CLOUD_NAME: "bad/name", CLOUDINARY_API_KEY: "123", CLOUDINARY_API_SECRET: "secret" })).toThrow();
  });

  it("uploads bounded JPEGs with random IDs, signed credentials and stripped metadata", async () => {
    const chunks: Buffer[] = [];
    const upload = vi.fn<CloudinaryTransport["uploadStream"]>((options, callback) => new Writable({
      write(chunk, _encoding, done) { chunks.push(Buffer.from(chunk)); done(); },
      final(done) {
        callback(undefined, {
          public_id: options.public_id, secure_url: `https://res.cloudinary.com/${config.cloudName}/image/authenticated/v123/${options.public_id}.jpg`,
          resource_type: "image", type: "authenticated", format: "jpg", width: 256, height: 256,
        });
        done();
      },
    }));
    const storage = createAvatarStorage(config, { uploadStream: upload, remove: vi.fn() });
    const stored = await storage.upload(image);
    const sent = Buffer.concat(chunks);
    expect(image.includes("test-photo-owner")).toBe(true);
    expect(sent.includes("test-photo-owner")).toBe(false);
    expect(sent.length).toBeLessThanOrEqual(49_152);
    const decoded = await sharp(sent).metadata();
    expect(decoded).toMatchObject({ format: "jpeg", width: 256, height: 256 });
    expect(decoded.exif).toBeUndefined();
    expect(decoded.icc).toBeUndefined();
    expect(stored.publicId).toMatch(/^kraxler\/test\/avatars\/protected\/[a-f\d-]{36}$/);
    expect(upload.mock.calls[0]![0]).toMatchObject({
      api_secret: config.apiSecret, type: "authenticated", use_filename: false, allowed_formats: ["jpg"], overwrite: false,
      transformation: [{ width: 256, height: 256, crop: "fill", flags: "force_strip" }],
    });
    expect(stored).not.toHaveProperty("url");
    const link = new URL(storage.downloadUrl(stored.publicId));
    expect(link.origin).toBe("https://api.cloudinary.com");
    expect(link.pathname).toBe("/v1_1/kraxler-test/image/download");
    expect(link.searchParams.get("type")).toBe("authenticated");
    expect(link.searchParams.get("public_id")).toBe(stored.publicId);
    expect(link.searchParams.get("signature")).toBeTruthy();
    expect(link.href).not.toContain(config.apiSecret);
    const issued = Number(link.searchParams.get("timestamp"));
    expect(Math.abs(Number(link.searchParams.get("expires_at")) - issued - 3600)).toBeLessThanOrEqual(1);
    expect(() => storage.downloadUrl("kraxler/test/topos/other")).toThrow();
    expect(() => storage.downloadUrl(stored.publicId.replace("/protected/", "/"))).toThrow();
    expect(() => storage.downloadUrl(stored.publicId.replace("/test/", "/production/"))).toThrow();
  });

  it("rejects malformed, oversized and non-thumbnail files before contacting Cloudinary", async () => {
    const uploadStream = vi.fn();
    const storage = createAvatarStorage(config, { uploadStream, remove: vi.fn() });
    for (const data of [
      Buffer.from([0xff, 0xd8, 0xff, 0xd9]),
      Buffer.concat([image.subarray(0, Math.floor(image.length / 2)), image.subarray(-2)]),
      Buffer.concat([image, Buffer.alloc(49_152), image.subarray(-2)]),
      await square().png().toBuffer(),
      await square(128, 512).jpeg().toBuffer(),
      await square(512, 512).jpeg().toBuffer(),
    ]) {
      await expect(storage.upload(data)).rejects.toMatchObject({ statusCode: 400, code: "invalid_avatar" });
    }
    expect(uploadStream).not.toHaveBeenCalled();
  });

  it("permits another upload when the time window resets", () => {
    const clock = vi.spyOn(Date, "now").mockReturnValue(0);
    try {
      const allow = createAvatarAllowance();
      for (let count = 0; count < 6; count++) allow("alice");
      expect(() => allow("alice")).toThrow();
      clock.mockReturnValue(60_000);
      expect(() => allow("alice")).not.toThrow();
    } finally { clock.mockRestore(); }
  });

  it("rejects unexpectedly hosted images and masks Cloudinary errors", async () => {
    const storage = createAvatarStorage(config, {
      uploadStream: (_options, callback) => new Writable({ final(done) { callback(undefined, { secure_url: "https://example.com/photo.jpg" }); done(); } }),
      remove: vi.fn(),
    });
    await expect(storage.upload(image)).rejects.toMatchObject({ statusCode: 503, code: "avatar_storage_unavailable" });
    await expect(createAvatarStorage(config, {
      uploadStream: () => { throw new Error(config.apiSecret); }, remove: vi.fn(),
    }).upload(image)).rejects.not.toThrow(config.apiSecret);
  });

  it("only removes images from Kraxler’s avatar folder and invalidates the CDN copy", async () => {
    const remove = vi.fn().mockResolvedValue({ result: "ok" });
    const storage = createAvatarStorage(config, { uploadStream: vi.fn(), remove });
    const publicId = `${config.avatarFolder}/9870c770-5b5e-4671-b91b-284491b6d111`;
    await storage.remove(publicId);
    expect(remove).toHaveBeenCalledWith(publicId, expect.objectContaining({ invalidate: true, resource_type: "image" }));
    expect(remove.mock.calls[0]![1].type).toBe("upload");
    const protectedId = publicId.replace("/avatars/", "/avatars/protected/");
    await storage.remove(protectedId);
    expect(remove).toHaveBeenCalledWith(protectedId, expect.objectContaining({ type: "authenticated", invalidate: true }));
    await expect(storage.remove("kraxler/topos/photo")).rejects.toThrow();
    expect(remove).toHaveBeenCalledTimes(2);
  });
});
