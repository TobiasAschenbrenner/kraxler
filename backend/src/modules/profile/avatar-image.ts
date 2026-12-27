import { ApiError } from "../../errors/api-error.js";

export const maxAvatarBytes = 48 * 1024;
const side = 256;
const invalid = () => new ApiError(400, "invalid_avatar", "Choose another photo.");

export function hasAvatarEnvelope(input: Buffer) {
  return input.length >= 4 && input.length <= maxAvatarBytes
    && input[0] === 0xff && input[1] === 0xd8 && input[2] === 0xff
    && input.at(-2) === 0xff && input.at(-1) === 0xd9;
}

// The mobile client sends a square thumbnail. Never pass the original bytes,
// metadata or trailing payloads to storage, even for an authenticated request.
export async function cleanAvatar(input: Buffer): Promise<Buffer> {
  if (!hasAvatarEnvelope(input)) throw invalid();

  // A missing platform binary should disable uploads, never sign-in or deletion.
  const { default: sharp } = await import("sharp").catch(() => {
    throw new ApiError(503, "avatar_processing_unavailable", "Couldn’t save photo. Try again.");
  });
  try {
    const photo = sharp(input, { limitInputPixels: side * side, failOn: "warning", ignoreIcc: true });
    const { format, width, height } = await photo.metadata();
    if (format !== "jpeg" || width !== side || height !== side) throw invalid();
    // Sharp drops EXIF, GPS, colour profiles, comments and other source metadata.
    for (const quality of [90, 75]) {
      const jpeg = await photo.jpeg({ quality }).toBuffer();
      if (jpeg.length <= maxAvatarBytes) return jpeg;
    }
  } catch {
    // Do not surface decoder output or the original data in an API response.
    throw invalid();
  }
  throw invalid();
}

// Per server process, limit photo submissions independently of normal profile edits.
export function createAvatarAllowance() {
  const attempts = new Map<string, number>();
  let windowStart = Date.now();
  return (uid: string) => {
    const now = Date.now();
    if (now - windowStart >= 60_000) {
      attempts.clear();
      windowStart = now;
    }
    const count = attempts.get(uid) ?? 0;
    if (count >= 6 || (count === 0 && attempts.size >= 1000)) {
      throw new ApiError(429, "avatar_throttled", "Please wait a minute before changing your photo.");
    }
    attempts.set(uid, count + 1);
  };
}
