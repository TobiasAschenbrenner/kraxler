import { z } from "zod";

import { gradeRankFor, gradeSystems } from "../routes/grade.js";
import { routeDisciplines } from "../routes/route.model.js";
import { hasAvatarEnvelope, maxAvatarBytes } from "./avatar-image.js";

const avatarSchema = z.string().max(4 * Math.ceil(maxAvatarBytes / 3)).refine((value) => {
  if (!/^[A-Za-z0-9+/]+={0,2}$/.test(value)) return false;
  const image = Buffer.from(value, "base64");
  return hasAvatarEnvelope(image) && image.toString("base64") === value;
}, "Use a JPEG avatar smaller than 48 KB.");

export const profileSchema = z.object({
  displayName: z.string().trim().min(1).max(80),
  avatarBase64: avatarSchema.nullable(),
  usesDefaultAvatar: z.boolean(),
}).strict().refine(
  ({ avatarBase64, usesDefaultAvatar }) => avatarBase64 === null || !usesDefaultAvatar,
  "A custom photo cannot also use the default avatar.",
);

export type ProfileUpdate = z.infer<typeof profileSchema>;

const styleSchema = z.strictObject({
  discipline: z.enum(routeDisciplines),
  scale: z.enum(gradeSystems),
  minimum: z.string().max(8).optional(),
  maximum: z.string().max(8).optional(),
}).refine(({ discipline, scale, minimum, maximum }) => {
  const boulderScale = scale === "fontainebleau" || scale === "vScale";
  if ((discipline === "bouldering") !== boulderScale) return false;
  const lower = minimum === undefined ? 0 : gradeRankFor(scale, minimum);
  const upper = maximum === undefined ? Infinity : gradeRankFor(scale, maximum);
  return lower !== undefined && upper !== undefined && lower <= upper;
}, "Choose a valid grade range for this discipline.");

export const preferencesSchema = z.strictObject({
  styles: z.array(styleSchema).max(routeDisciplines.length).refine(
    (styles) => new Set(styles.map((style) => style.discipline)).size === styles.length,
    "Choose each discipline once.",
  ),
  onboarding: z.enum(["completed", "skipped"]).optional(),
});

export type ProfilePreferences = z.infer<typeof preferencesSchema>;
