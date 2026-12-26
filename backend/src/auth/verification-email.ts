import { readFileSync } from "node:fs";
import { z } from "zod";

import { ApiError } from "../errors/api-error.js";

const template = readFileSync(new URL("../../emails/account.html", import.meta.url), "utf8");
const messages = {
  verifyEmail: {
    subject: "Verify your Kraxler email",
    text: "Verify your email address to finish setting up Kraxler.",
    button: "Verify email",
    footer: "If you didn’t create a Kraxler account, you can ignore this email.",
  },
  verifyAndChangeEmail: {
    subject: "Confirm your new email",
    text: "Confirm this address to use it to sign in to Kraxler.",
    button: "Confirm new email",
    footer: "If you didn’t request this change, you can ignore this email.",
  },
  resetPassword: {
    subject: "Reset your Kraxler password",
    text: "Choose a new password for your Kraxler account.",
    button: "Reset password",
    footer: "If you didn’t request a reset, you can ignore this email. Your password won’t change.",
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
  const html = template.replaceAll("{{assetOrigin}}", origin)
    .replaceAll("{{subject}}", message.subject)
    .replaceAll("{{message}}", message.text)
    .replaceAll("{{button}}", message.button)
    .replaceAll("{{footer}}", message.footer)
    .replaceAll("{{actionUrl}}", action.href.replaceAll("&", "&amp;"));
  return {
    subject: message.subject,
    html,
    text: message.text + "\n\n" + action.href + "\n\n" + message.footer,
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
