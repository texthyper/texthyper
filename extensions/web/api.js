// Talks to a Texthyper server with the token stored in extension storage.
// Standard WebExtension APIs only; `browser` where the browser has it,
// `chrome` otherwise.
export const ext = globalThis.browser ?? globalThis.chrome;

export const DEFAULT_SERVER = "https://app.texthyper.com";

export async function settings() {
  const stored = await ext.storage.local.get(["server", "token", "email", "fromApp"]);
  const { server = DEFAULT_SERVER, token, email, fromApp } = stored.token ? stored : { ...stored, ...(await appToken()) };
  return { server, token, email, fromApp: Boolean(fromApp) };
}

async function server() {
  const { server = DEFAULT_SERVER } = await ext.storage.local.get("server");
  return server;
}

// What someone typed as their server: a bare host gets https, and only the
// address up to its path is kept. Returns null when there is no host in it.
export function normalizeServer(input) {
  const trimmed = String(input ?? "").trim();
  if (!trimmed) return null;
  const scheme = trimmed.match(/^([a-z][a-z0-9+.-]*):\/\//i)?.[1];
  if (scheme && !/^https?$/i.test(scheme)) return null;
  try {
    const url = new URL(scheme ? trimmed : `https://${trimmed}`);
    return url.hostname ? url.origin + url.pathname.replace(/\/+$/, "") : null;
  } catch {
    return null;
  }
}

// The token belongs to the server that issued it, so the server only changes
// while logged out. Logging out keeps the server.
export async function setServer(input) {
  const server = normalizeServer(input);
  if (!server) throw new Error("Enter a server address, like texthyper.example.com.");
  const { token } = await ext.storage.local.get("token");
  if (token) throw new Error("Log out to change the server.");
  if (server === DEFAULT_SERVER) await ext.storage.local.remove("server");
  else await ext.storage.local.set({ server });
  return server;
}

// In Safari the extension ships inside the Texthyper app, which answers
// native messages with its token: signing in to the app signs in here too.
// The token comes with the server the app is logged in to, and the extension
// follows it there. Other browsers have no app to ask (and no nativeMessaging
// permission).
async function appToken() {
  if (!ext.runtime.sendNativeMessage) return {};
  let reply;
  try {
    reply = await ext.runtime.sendNativeMessage("com.texthyper.app", { type: "token" });
  } catch {
    return {};
  }
  const { declinedAppToken } = await ext.storage.local.get("declinedAppToken");
  const server = appServer(reply?.server);
  if (!reply?.token || reply.token === declinedAppToken || !server) return {};
  const adopted = { server, token: reply.token, email: reply.email, fromApp: true };
  await ext.storage.local.set(adopted);
  return adopted;
}

// Early versions of the app talk to the apex, where the API answers too but
// links to articles belong on the app host.
function appServer(url) {
  const server = normalizeServer(url);
  return server && `app.${new URL(server).host}` === new URL(DEFAULT_SERVER).host ? DEFAULT_SERVER : server;
}

// The app's token belongs to the app: the extension forgets it instead of
// revoking it, and does not pick it up again.
async function forgetToken() {
  const { token, fromApp } = await ext.storage.local.get(["token", "fromApp"]);
  await ext.storage.local.remove(["token", "email", "fromApp"]);
  if (fromApp) await ext.storage.local.set({ declinedAppToken: token });
}

export async function signedIn() {
  const { token } = await settings();
  return Boolean(token);
}

// Whether a new account is free for good, for the login page.
export async function foundingOffer() {
  const response = await fetch(`${await server()}/api/v1/founding_offer`, { headers: { Accept: "application/json" } });
  return response.ok ? response.json() : null;
}

// Logging in takes two steps: the address gets a six-digit code by email,
// and the code buys the token this browser keeps.
export async function requestCode(email) {
  const response = await fetch(`${await server()}/api/v1/login_codes`, {
    method: "POST",
    headers: { "Content-Type": "application/json", Accept: "application/json" },
    body: JSON.stringify({ email })
  });
  const body = await response.json().catch(() => ({}));
  if (!response.ok) throw new Error(body.error || (body.errors || []).join(", ") || `Could not send a code (${response.status})`);
  return body;
}

export async function signIn(email, code) {
  const response = await fetch(`${await server()}/api/v1/tokens`, {
    method: "POST",
    headers: { "Content-Type": "application/json", Accept: "application/json" },
    body: JSON.stringify({ email, code, device_name: deviceName(), platform: "extension" })
  });
  const body = await response.json().catch(() => ({}));
  if (!response.ok) throw new Error(body.error || `Log in failed (${response.status})`);
  await ext.storage.local.remove("fromApp");
  await ext.storage.local.set({ token: body.token, email: body.user.email_address });
  return body;
}

export async function signOut() {
  const { fromApp } = await settings();
  try {
    if (!fromApp) await request("DELETE", "/api/v1/tokens/current");
  } finally {
    await forgetToken();
  }
}

export async function request(method, path, body) {
  const { server, token } = await settings();
  if (!token) throw new ApiError("Not logged in", 401);
  const response = await fetch(`${server}${path}`, {
    method,
    headers: {
      Accept: "application/json",
      Authorization: `Bearer ${token}`,
      ...(body ? { "Content-Type": "application/json" } : {})
    },
    body: body ? JSON.stringify(body) : undefined
  });
  if (response.status === 204) return null;
  const json = await response.json().catch(() => ({}));
  if (!response.ok) {
    if (response.status === 401) await forgetToken();
    throw new ApiError(json.error || (json.errors || []).join(", ") || `Request failed (${response.status})`, response.status);
  }
  return json;
}

export class ApiError extends Error {
  constructor(message, status) {
    super(message);
    this.status = status;
  }
}


// iPadOS Safari presents itself as a Mac; a touch screen gives it away.
export function os() {
  const ua = navigator.userAgent;
  if (/iPhone/.test(ua)) return "iPhone";
  if (/iPad/.test(ua) || (/Mac/.test(ua) && navigator.maxTouchPoints > 1)) return "iPad";
  return /Mac/.test(ua) ? "Mac" : /Windows/.test(ua) ? "Windows" : /Linux/.test(ua) ? "Linux" : "";
}

export function browserName() {
  const ua = navigator.userAgent;
  return /Firefox\//.test(ua) ? "Firefox" : /Edg\//.test(ua) ? "Edge" : /Safari\//.test(ua) && !/Chrome\//.test(ua) ? "Safari" : "Chrome";
}

function deviceName() {
  return [browserName(), os()].filter(Boolean).join(" on ") + " extension";
}
