// Saves the current page (toolbar button, keyboard shortcut, context menu)
// and answers the overlay's follow-up actions: tag, move, archive.
import { browserName, ext, request, settings, signedIn } from "./api.js";

const MENU_PAGE = "texthyper-save-page";
const MENU_LINK = "texthyper-save-link";

ext.runtime.onInstalled.addListener(() => {
  ext.contextMenus.removeAll(() => {
    ext.contextMenus.create({ id: MENU_PAGE, title: "Save page to Texthyper", contexts: ["page", "selection", "image", "video", "audio"] });
    ext.contextMenus.create({ id: MENU_LINK, title: "Save link to Texthyper", contexts: ["link"] });
  });
});

ext.action.onClicked.addListener((tab) => savePage(tab));

// Reachable from the service worker console and the extension test.
globalThis.texthyper = { savePage, saveLink };

ext.contextMenus.onClicked.addListener((info, tab) => {
  if (info.menuItemId === MENU_LINK && info.linkUrl) saveLink(info.linkUrl, tab);
  else if (info.menuItemId === MENU_PAGE) savePage(tab);
});

// Firefox's new tab page is opt-in, which a manifest override can't be: once
// the setting is on (and the "tabs" permission granted with it, which is what
// lets the extension see a tab's address), a tab that opens on the browser's
// new tab page is sent to ours instead. Chrome's store forbids this; there
// Texthyper New Tab (extensions/newtab) shows the page.
if (browserName() === "Firefox") {
  ext.tabs.onCreated.addListener(async (tab) => {
    if (tab.url !== "about:newtab") return;
    const { newTab } = await ext.storage.local.get("newTab");
    if (newTab) ext.tabs.update(tab.id, { url: ext.runtime.getURL("newtab.html") });
  });
}

ext.runtime.onMessage.addListener((message, _sender, sendResponse) => {
  handle(message).then(sendResponse, (error) => sendResponse({ error: error.message, status: error.status }));
  return true;
});

async function handle(message) {
  switch (message.type) {
    case "archive":
      return request("PATCH", `/api/v1/articles/${message.id}`, { archived: true });
    case "tags":
      return request("PATCH", `/api/v1/articles/${message.id}`, { tags: message.tags });
    case "move":
      return request("PATCH", `/api/v1/articles/${message.id}`, { folder_id: message.folderId });
    case "folders":
      return request("GET", "/api/v1/folders");
    case "create-folder":
      return request("POST", "/api/v1/folders", { name: message.name });
    case "settings":
      return settings();
    case "open-options":
      return ext.runtime.openOptionsPage();
    default:
      throw new Error(`Unknown message ${message.type}`);
  }
}

// Saves the page as the user sees it: the overlay script collects the
// rendered DOM so paywalled and logged-in pages come through whole.
async function savePage(tab) {
  if (!(await signedIn())) return ext.runtime.openOptionsPage();
  if (!tab?.id || !/^https?:/i.test(tab.url || "")) return;

  let page;
  try {
    await ext.scripting.executeScript({ target: { tabId: tab.id }, files: ["content.js"] });
    [{ result: page }] = await ext.scripting.executeScript({ target: { tabId: tab.id }, func: () => globalThis.__texthyperCollect?.() });
  } catch {
    page = null;
  }

  const body = page?.url ? { url: page.url, title: page.title, html: page.html } : { url: tab.url, title: tab.title };
  try {
    const article = await request("POST", "/api/v1/articles", body);
    await show(tab, { state: "saved", article });
  } catch (error) {
    if (error.status === 401) ext.runtime.openOptionsPage();
    await show(tab, { state: "failed", error: error.message });
  }
}

async function saveLink(url, tab) {
  if (!(await signedIn())) return ext.runtime.openOptionsPage();
  try {
    const article = await request("POST", "/api/v1/articles", { url });
    await show(tab, { state: "saved", article });
  } catch (error) {
    await show(tab, { state: "failed", error: error.message });
  }
}

// Shows the result in the page; if scripts cannot run there (browser pages,
// the Web Store) a badge on the toolbar icon stands in.
async function show(tab, result) {
  const { server } = await settings();
  try {
    await ext.scripting.executeScript({ target: { tabId: tab.id }, files: ["content.js"] });
    await ext.tabs.sendMessage(tab.id, { type: "result", server, ...result });
  } catch {
    const ok = result.state === "saved";
    await ext.action.setBadgeBackgroundColor({ tabId: tab.id, color: ok ? "#2f7d4f" : "#b3261e" });
    await ext.action.setBadgeText({ tabId: tab.id, text: ok ? "✓" : "!" });
    setTimeout(() => ext.action.setBadgeText({ tabId: tab.id, text: "" }), 3000);
  }
}
