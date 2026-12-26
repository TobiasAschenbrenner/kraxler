import { readFileSync } from "node:fs";
import { runInNewContext } from "node:vm";
import { expect, it, vi } from "vitest";

const script = readFileSync(new URL("../public/account/action.js", import.meta.url), "utf8");

async function openPage(result = "resetReady") {
  const handlers = new Map<string, (event: { preventDefault(): void }) => Promise<void>>();
  const makeElement = () => ({
    hidden: true, disabled: false, value: "", textContent: "",
    addEventListener(name: string, handler: (event: { preventDefault(): void }) => Promise<void>) {
      handlers.set(name, handler);
    },
    setAttribute() {}, classList: { toggle() {} },
  });
  const fields = new Map<string, ReturnType<typeof makeElement>>();
  function field(key: string) {
    if (!fields.has(key)) fields.set(key, makeElement());
    return fields.get(key)!;
  }
  const send = vi.fn<typeof fetch>().mockResolvedValueOnce(Response.json({ result, webKey: "fixture" }));
  await runInNewContext(script, {
    URL, URLSearchParams, AbortSignal, fetch: send, history: { replaceState() {} },
    location: { search: "?apiKey=ignored", hash: "#mode=resetPassword&oobCode=example", pathname: "/account/action" },
    document: { querySelector: field },
  });
  const submit = () => handlers.get("submit")!({ preventDefault() {} });
  expect(send).toHaveBeenCalledExactlyOnceWith("/account/confirm", expect.objectContaining({
    body: JSON.stringify({ mode: "resetPassword", oobCode: "example" }),
  }));
  return { field, submit, send };
}

it("checks length and matching locally and submits the new secret only once directly to Firebase", async () => {
  const { field, send, submit } = await openPage();
  expect(field("#reset").hidden).toBe(false);
  field("#password").value = "short";
  await submit();
  expect(field("#warning").textContent).toContain("15 characters");
  const secret = "local sample password";
  field("#password").value = secret;
  await submit();
  expect(field("#warning").textContent).toContain("match");
  expect(send).toHaveBeenCalledTimes(1);
  field("#confirmation").value = secret;
  send.mockResolvedValueOnce(Response.json({ requestType: "PASSWORD_RESET" }));
  await Promise.all([submit(), submit()]);
  expect(send).toHaveBeenCalledTimes(2);
  const [url, options] = send.mock.calls[1]!;
  expect(String(url)).toBe("https://identitytoolkit.googleapis.com/v1/accounts:resetPassword?key=fixture");
  expect(options).toMatchObject({
    method: "POST", redirect: "error", referrerPolicy: "no-referrer", credentials: "omit",
    body: JSON.stringify({ oobCode: "example", newPassword: secret }),
  });
  expect(field("h1").textContent).toBe("Password updated");
  expect(field("#reset").hidden).toBe(true);
  expect(field("#password").value).toBe("");
  expect(field("#confirmation").value).toBe("");
});

it("keeps the form hidden for used links", async () => {
  const { field, submit, send } = await openPage("invalid");
  expect(field("#reset").hidden).toBe(true);
  await submit();
  expect(send).toHaveBeenCalledTimes(1);
});

it("allows retry after interruption and handles a code expiring during entry", async () => {
  const { field, submit, send } = await openPage();
  field("#password").value = field("#confirmation").value = "local sample password";
  send.mockRejectedValueOnce(new Error("offline"));
  await submit();
  expect(field("#warning").textContent).toContain("internet connection");
  expect(field("#reset button").disabled).toBe(false);
  send.mockResolvedValueOnce(Response.json({ error: { message: "EXPIRED_OOB_CODE" } }, { status: 400 }));
  await submit();
  expect(field("#reset").hidden).toBe(true);
  expect(field("h1").textContent).toContain("expired");
});
