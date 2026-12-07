import { foundingOffer, os, settings, setServer, requestCode, signIn, signOut } from "./api.js";

const signedOut = document.getElementById("signed-out");
const signedIn = document.getElementById("signed-in");
const emailForm = document.getElementById("email-form");
const codeForm = document.getElementById("code-form");
const error = document.getElementById("error");
const serverField = emailForm.elements.server;
const changeServer = document.getElementById("change-server");

async function refresh() {
  const { server, token, email, fromApp } = await settings();
  signedOut.hidden = Boolean(token);
  signedIn.hidden = !token;
  document.getElementById("email").textContent = email || "";
  document.getElementById("from-app").hidden = !fromApp;
  const serverLink = document.getElementById("server-link");
  serverLink.href = server;
  serverLink.textContent = new URL(server).host;
  showServer(server);
  serverField.hidden = true;
  changeServer.hidden = false;
  showStep("email");
  if (!token) showFoundingOffer();
}

// Nice to know, so a failure stays quiet.
async function showFoundingOffer() {
  const offer = await foundingOffer().catch(() => null);
  const text = offer?.open ? ` Free for the first ${offer.limit.toLocaleString("en")} accounts.` : "";
  document.getElementById("founding-offer").textContent = text;
}

function showServer(server) {
  serverField.value = server;
  document.getElementById("server-host").textContent = server.replace(/^https?:\/\//, "");
}

function showStep(step) {
  emailForm.hidden = step !== "email";
  codeForm.hidden = step !== "code";
  error.hidden = true;
  if (step === "code") codeForm.elements.code.focus();
}

// fetch rejects with a TypeError when the server cannot be reached at all.
function showError(e) {
  error.textContent = e instanceof TypeError ? `Could not reach ${new URL(serverField.value).host}. Check the server address or try again later.` : e.message;
  error.hidden = false;
}

async function busy(form, work) {
  const button = form.querySelector("button[type=submit]");
  button.disabled = true;
  try {
    await work();
  } catch (e) {
    showError(e);
  } finally {
    button.disabled = false;
  }
}

emailForm.addEventListener("submit", (event) => {
  event.preventDefault();
  busy(emailForm, async () => {
    if (!serverField.hidden) {
      showServer(await setServer(serverField.value));
      showFoundingOffer();
    }
    await requestCode(emailForm.elements.email.value);
    document.getElementById("code-email").textContent = emailForm.elements.email.value;
    codeForm.elements.code.value = "";
    showStep("code");
  });
});

codeForm.addEventListener("submit", (event) => {
  event.preventDefault();
  busy(codeForm, async () => {
    await signIn(emailForm.elements.email.value, codeForm.elements.code.value);
    await refresh();
  });
});

// Safari on iPhone and iPad: no toolbar, keyboard shortcut or context menu.
if (["iPhone", "iPad"].includes(os())) {
  document.getElementById("how-to-save").textContent = "On any page, open Safari's page menu (left of the address) and tap Texthyper to save it.";
}

changeServer.addEventListener("click", () => {
  changeServer.hidden = true;
  serverField.hidden = false;
  serverField.focus();
});

document.getElementById("use-another-email").addEventListener("click", () => showStep("email"));

document.getElementById("sign-out").addEventListener("click", async () => {
  await signOut();
  await refresh();
});

refresh();
