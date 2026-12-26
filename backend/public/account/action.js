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
  expired: ["This link has expired", "Request a new link in Kraxler.", "M18 9v10l6 3M32 18a14 14 0 1 1-28 0 14 14 0 1 1 28 0"],
  invalid: ["This link is invalid", "It may have already been used. Request a new link in Kraxler.", "M10 10l16 16M26 10L10 26"],
  unavailable: ["We couldn’t check your link", "Check your connection and try again.", "M18 8v13M18 27v1"],
};

const retry = document.querySelector("button");
function display(result) {
  const [title, caption, icon] = messages[result];
  document.title = title + " · Kraxler";
  document.querySelector("h1").textContent = title;
  document.querySelector("#caption").textContent = caption;
  document.querySelector("#icon").setAttribute("d", icon);
  document.querySelector("#badge").classList.toggle("success", icon === check);
  retry.hidden = result !== "unavailable";
}

async function confirmLink() {
  if (!oobCode || !["verifyEmail", "verifyAndChangeEmail"].includes(mode)) {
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
    const { result } = await response.json();
    display(response.ok && Object.hasOwn(messages, result) ? result : "unavailable");
  } catch {
    display("unavailable");
  } finally {
    retry.disabled = false;
  }
}

retry.addEventListener("click", confirmLink);
confirmLink();
