# Texthyper New Tab

A second Chrome extension that puts one of your Texthyper highlights on every new tab. It exists because the Chrome Web Store allows a new tab page only through the manifest's `chrome_url_overrides`, which is on for as long as the extension is installed: installing this one is how you turn the page on, removing it turns it off. Firefox doesn't need it; there the main extension's options have a switch (`extensions/web/README.md`).

It holds no logic and no login. Its `newtab.html` frames the main extension's own `newtab.html` (`chrome-extension://oaomlakimoeckgnjnanonhfgacaklkca/newtab.html`, a web accessible resource), so the page runs with the main extension's token and storage, and nothing passes between the two. Without the main extension it asks for it instead. The main extension's options link to it through https://texthyper.com/new-tab, which redirects to `chrome_new_tab_url` in `config/texthyper.yml`.

## Develop

Load both folders unpacked at `chrome://extensions`. An unpacked main extension has another ID than the store's, so set `TEXTHYPER_ID` in `newtab.js` to the ID Chrome shows for it while you test (and don't commit that).

## Store

`bin/pack-extension newtab` writes `tmp/texthyper-new-tab-<version>.zip`. Listing copy: the "Texthyper New Tab" section of the extensions' store listing, which stays out of the public repository.

Chrome Web Store ID `fdnploknojecegjpmbmifdjhmogfdlnl`: https://chromewebstore.google.com/detail/fdnploknojecegjpmbmifdjhmogfdlnl (1.0.0 submitted 2026-12-10). `chrome_new_tab_url` in `config/texthyper.yml` points there.
