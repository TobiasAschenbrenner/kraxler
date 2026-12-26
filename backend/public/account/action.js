"use strict";

// New links keep their code in the fragment, even if a mail client adds a query.
const fragment = new URLSearchParams(location.hash.slice(1));
const query = fragment.has("oobCode") ? fragment : new URLSearchParams(location.search);
const mode = query.get("mode");
const oobCode = query.get("oobCode");
history.replaceState(null, "", location.pathname);

const check = "M6 19l8 8L30 9";
const messages = {
  verified: ["Email verified", "Open Kraxler on your iPhone to continue.", check],
  updated: ["Email updated", "Use your new email the next time you sign in.", check],
  resetReady: ["Reset password", "", "M10 15V11a8 8 0 0 1 16 0v4M7 15h22v17H7zM18 22v4"],
  reset: ["Password updated", "Open Kraxler and sign in with your new password.", check],
  expired: ["This link has expired", "Request a new link in Kraxler.", "M18 9v10l6 3M32 18a14 14 0 1 1-28 0 14 14 0 1 1 28 0"],
  invalid: ["This link is invalid", "It may have already been used. Request a new link in Kraxler.", "M10 10l16 16M10 26l16-16"],
  unavailable: ["We couldn’t check your link", "Check your connection and try again.", "M18 8v13M18 27v1"],
};

const retry = document.querySelector("#retry");
const form = document.querySelector("#reset");
const password = document.querySelector("#password");
const confirmation = document.querySelector("#confirmation");
const warning = document.querySelector("#warning");
const submit = document.querySelector("#reset button");
let webKey;

function display(result) {
  const [title, caption, icon] = messages[result];
  document.title = title + " · Kraxler";
  document.querySelector("h1").textContent = title;
  document.querySelector("#caption").textContent = caption;
  document.querySelector("#icon").setAttribute("d", icon);
  document.querySelector("#badge").classList.toggle("success", icon === check);
  retry.hidden = result !== "unavailable";
  form.hidden = result !== "resetReady";
  if (form.hidden) {
    password.value = confirmation.value = "";
    webKey = undefined;
  }
}

async function confirmLink() {
  if (!oobCode || !["verifyEmail", "verifyAndChangeEmail", "resetPassword"].includes(mode)) {
    display("invalid");
    return;
  }
  retry.disabled = true;
  try {
    const response = await fetch("/account/confirm", {
      method: "POST", headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ mode, oobCode }), credentials: "omit", redirect: "error",
      signal: AbortSignal.timeout(25000),
    });
    const data = await response.json();
    if (mode === "resetPassword" && data.result === "resetReady" && response.ok && data.webKey) {
      webKey = data.webKey;
      display("resetReady");
    } else {
      const known = ["verified", "updated", "expired", "invalid"].includes(data.result);
      display(response.ok && known ? data.result : "unavailable");
    }
  } catch {
    display("unavailable");
  } finally {
    retry.disabled = false;
  }
}

function warn(text) {
  warning.textContent = text;
  warning.hidden = false;
}

async function resetPassword(event) {
  event.preventDefault();
  if (!webKey || submit.disabled || form.hidden) return;
  if (Array.from(password.value).length < 15) return warn("Use at least 15 characters.");
  if (password.value !== confirmation.value) return warn("Passwords don’t match.");

  submit.disabled = true;
  password.disabled = confirmation.disabled = true;
  warning.hidden = true;
  try {
    const url = new URL("https://identitytoolkit.googleapis.com/v1/accounts:resetPassword");
    url.searchParams.set("key", webKey);
    const response = await fetch(url, {
      method: "POST", headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ oobCode, newPassword: password.value }),
      credentials: "omit", redirect: "error", referrerPolicy: "no-referrer",
      signal: AbortSignal.timeout(15000),
    });
    const data = await response.json();
    if (response.ok && data.requestType === "PASSWORD_RESET" && !data.error) {
      display("reset");
      return;
    }
    const error = data.error?.message?.split(" : ")[0];
    if (error === "EXPIRED_OOB_CODE") display("expired");
    else if (["INVALID_OOB_CODE", "USER_DISABLED", "USER_NOT_FOUND"].includes(error)) display("invalid");
    else if (["WEAK_PASSWORD", "PASSWORD_DOES_NOT_MEET_REQUIREMENTS"].includes(error)) {
      warn("Choose a stronger password.");
    } else if (error === "TOO_MANY_ATTEMPTS_TRY_LATER") warn("Too many attempts. Try again later.");
    else warn("Couldn’t reset your password. Try again.");
  } catch {
    warn("Check your internet connection and try again.");
  } finally {
    submit.disabled = false;
    password.disabled = confirmation.disabled = false;
  }
}

retry.addEventListener("click", confirmLink);
form.addEventListener("input", () => { warning.hidden = true; });
form.addEventListener("submit", resetPassword);
confirmLink();
