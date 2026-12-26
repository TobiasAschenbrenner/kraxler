import { Schema, model } from "mongoose";

import type { ProfilePreferences } from "./profile.validation.js";

export interface UserProfile {
  userId: string;
  displayName: string | null;
  preferences?: ProfilePreferences;
  avatarBase64: string | null;
  avatarUrl: string | null;
  avatarPublicId: string | null;
  usesDefaultAvatar: boolean;
  __v: number;
}

const preferences = new Schema<ProfilePreferences>({
  styles: [{
    _id: false,
    discipline: { type: String, required: true },
    scale: { type: String, required: true },
    minimum: String,
    maximum: String,
  }],
  onboarding: { type: String, enum: ["completed", "skipped"] },
}, { _id: false });

const profileSchema = new Schema<UserProfile>(
  {
    userId: { type: String, required: true, maxlength: 128 },
    // A preference-only profile still inherits the identity provider's name and photo.
    displayName: { type: String, default: null, trim: true, maxlength: 80 },
    preferences: { type: preferences, default: undefined },
    avatarBase64: { type: String, default: null, maxlength: 65_536 },
    avatarUrl: { type: String, default: null, maxlength: 2048 },
    avatarPublicId: { type: String, default: null, maxlength: 255 },
    usesDefaultAvatar: { type: Boolean, default: false },
  },
  { timestamps: true },
);

profileSchema.index({ userId: 1 }, { unique: true });

export const UserProfileModel = model<UserProfile>("UserProfile", profileSchema);
