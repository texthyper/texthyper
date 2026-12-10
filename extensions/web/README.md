# Texthyper browser extension

One Manifest V3 WebExtension for Chrome, other Chromium browsers and Firefox, written against the standard `browser`/`chrome` APIs so Safari (wrapped by the iOS project) can load the same files too.

## What it does

- The toolbar button, `Alt+Shift+S`, or "Save page to Texthyper" in the context menu saves the current page. The rendered DOM goes along with the URL, so paywalled and logged-in pages are saved as you see them; the server extracts the article from it.
- "Save link to Texthyper" on a link saves it without opening it.
- A small card in the corner confirms the save, with Tag, Move and Archive like Instapaper's share sheet, and a link to open the article. On pages scripts cannot run on (browser pages, the Web Store) a badge on the icon stands in.
- An opt-in new tab page (`newtab.html`): each new tab shows one of your highlights at random (`GET /api/v1/highlights/random`), marked in its color, with a link to it in the article. Its theme (system, light, sepia, dark, black) is picked at the bottom of the page. The next highlight is fetched while you look at this one and kept in `localStorage`, so a tab shows one at once. How it is turned on differs:
  - Firefox: "Show a highlight on every new tab" in the options page. A manifest `chrome_url_overrides` can't be switched off, so the setting asks for the optional `tabs` permission and the background sends a tab that opens on the browser's new tab page to ours (`tabs.onCreated`); turning it off gives the permission back.
  - Chrome and the other Chromium browsers: the Chrome Web Store allows a new tab page only through that override, so the options page links to a second extension, Texthyper New Tab (`extensions/newtab`), which frames this `newtab.html` (listed in `web_accessible_resources` for that). Its links open with `target="_top"`.
  - Safari: hidden; Safari has its own new tab setting.
- The options page logs in with an email address and the six-digit code it is sent (`POST /api/v1/login_codes`, then `POST /api/v1/tokens`) and keeps only the token, which you can revoke from Settings → API tokens in Texthyper. It talks to `https://app.texthyper.com` unless you pick another server: "Server: app.texthyper.com" under the login form reveals a field for the address of a dev or self-hosted server (`http://app.localhost:3000`, say). The server is kept in extension storage and can only be changed while logged out, so a token never goes to a host that did not issue it.

No files are built: `manifest.json` and the scripts next to it are the extension.

## Install for development

Chrome: `chrome://extensions` → Developer mode → Load unpacked → pick this folder. Click the Texthyper icon once to open the options page and log in (pin the icon from the puzzle menu).

Firefox: `about:debugging#/runtime/this-firefox` → Load Temporary Add-on → pick `manifest.json`.

Safari (Mac, iPhone, iPad): the iOS project wraps this folder. It copies the files in at build time and adds `nativeMessaging` (see "The Safari extension" in `ios/README.md`). Inside the iPhone and iPad app, the extension asks the app for its token when it has none (`appToken` in `api.js`), so it is logged in once the app is, on the server the app uses. Logging out then only forgets that token. Safari on iOS shows no extension context menus, so the options page explains the page menu there instead.

## Files

| File | Role |
| --- | --- |
| `background.js` | Service worker: toolbar button, context menu, the save itself, and the card's follow-up requests |
| `content.js` | Injected on demand: collects the page HTML and shows the card in a shadow root |
| `api.js` | Fetch wrapper with the stored token; shared by the background and the options page |
| `options.html/.css/.js` | Log in, log out, the new tab setting |
| `newtab.html/.css/.js`, `newtab-theme.js` | The new tab page (Firefox opens it directly, Chrome through Texthyper New Tab); `newtab-theme.js` sets the theme before the page paints |
| `fonts/` | Instrument Serif and Geist for the options page, copied from `vendor/fonts/` |
| `icons/` | `icon.svg` and the PNG sizes rendered from it (`rsvg-convert -w N -h N icon.svg -o icon-N.png`) |

Permissions: `activeTab` and `scripting` (read the page you clicked on, nothing else), `contextMenus`, `storage`, and `tabs` only while the new tab page is on in Firefox (optional, asked for when it is turned on). The server allows cross-origin calls to `/api/*` from any origin (`config/initializers/cors.rb`), so no host permissions are needed, for texthyper.com or for a server of your own.

## Stores

`bin/pack-extension` writes `tmp/texthyper-extension-<version>.zip` from this folder (README left out) for AMO, and `-chrome.zip` for the Chrome Web Store without `optional_permissions`, which only Firefox's new tab setting uses. Screenshots and promo tiles are in `extensions/store/` (outside this folder so they stay out of the package).

| Store | ID | Listing |
| --- | --- | --- |
| Chrome Web Store (Chrome, Edge, Brave, Arc, Vivaldi, Opera) | `oaomlakimoeckgnjnanonhfgacaklkca` | https://chromewebstore.google.com/detail/texthyper/oaomlakimoeckgnjnanonhfgacaklkca (1.0.0 public since 2026-10-28) |
| Firefox AMO | `texthyper@texthyper.com` | https://addons.mozilla.org/firefox/addon/texthyper/ (1.0.0 public since 2026-10-30) |

Once a listing is live, fill in its row and the matching key in `config/texthyper.yml` (`chrome_web_store_url`, `firefox_addon_url`), which the homepage reads.

Firefox differences live in the one manifest: Firefox ignores `background.service_worker` and runs `background.scripts` (Chrome does the reverse), and `browser_specific_settings.gecko` declares the add-on ID and the data Firefox's install prompt lists (`data_collection_permissions`, which needs Firefox 140). `npx web-ext lint --source-dir extensions/web` should report only the `service_worker` warning.
