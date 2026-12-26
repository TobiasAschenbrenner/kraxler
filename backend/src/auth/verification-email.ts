import { readFileSync } from "node:fs";
import { z } from "zod";

import { ApiError } from "../errors/api-error.js";

const messages = {
  verifyEmail: {
    subject: "Verify your Kraxler email",
    text: "Verify your email address to finish setting up Kraxler.",
    html: readFileSync(new URL("../../emails/verify-email.html", import.meta.url), "utf8"),
  },
  verifyAndChangeEmail: {
    subject: "Confirm your new email",
    text: "Confirm this address to use it to sign in to Kraxler.",
    html: readFileSync(new URL("../../emails/confirm-new-email.html", import.meta.url), "utf8"),
  },
};

export type EmailMode = keyof typeof messages;

function renderVerificationEmail(origin: string, mode: EmailMode, link: string) {
  const params = new URL(link).searchParams;
  const code = params.get("oobCode");
  if (params.get("mode") !== mode || !code || !/^[A-Za-z0-9_-]{1,2048}$/.test(code)) {
    throw new Error("Invalid Firebase action.");
  }
  // Fragments stay in the browser, keeping one-time codes out of proxy logs.
  const action = new URL("/account/action", origin);
  action.hash = new URLSearchParams({ mode, oobCode: code }).toString();
  const message = messages[mode];
  const html = message.html.replaceAll("{{assetOrigin}}", origin)
    .replaceAll("{{actionUrl}}", action.href.replaceAll("&", "&amp;"));
  return {
    subject: message.subject,
    html,
    text: message.text + "\n\n" + action.href + "\n\nIf you didn’t request this, ignore this email.",
  };
}

export function createResendSender(apiKey: string, origin: string, transport = fetch) {
  const base = new URL(origin);
  if (base.protocol !== "https:" || base.origin !== origin || !base.hostname || base.port || !/^[a-z0-9.-]+$/.test(base.hostname)) {
    throw new Error("Set KRAXLER_EMAIL_ORIGIN to a bare HTTPS origin without a trailing slash.");
  }
  return async (to: string, mode: EmailMode, link: string) => {
    const message = renderVerificationEmail(origin, mode, link);
    const response = await transport("https://api.resend.com/emails", {
      method: "POST",
      headers: { Authorization: "Bearer " + apiKey, "Content-Type": "application/json" },
      redirect: "error",
      signal: AbortSignal.timeout(10_000),
      body: JSON.stringify({ from: "Kraxler <accounts@auth.kraxler.app>", to: [to], ...message }),
    });
    if (response.status === 429) {
      throw new ApiError(429, "throttled", "Please try again later.");
    }
    if (!response.ok || !z.object({ id: z.string().min(1) }).safeParse(await response.json()).success) {
      throw new Error("Delivery was not accepted.");
    }
  };
}
