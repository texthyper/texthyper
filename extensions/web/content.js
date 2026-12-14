// Injected on demand. Collects the rendered page for the save, then shows
// the "Saved" card with Tag, Move and Archive in a shadow root so the page's
// styles cannot touch it.
(() => {
  if (globalThis.__texthyperCollect) return;
  const ext = globalThis.browser ?? globalThis.chrome;
  const MAX_HTML = 5 * 1024 * 1024;

  globalThis.__texthyperCollect = async () => {
    const html = (await googleDocText()) ?? document.documentElement.outerHTML;
    return {
      url: document.location.href,
      title: document.title,
      html: html.length > MAX_HTML ? null : html
    };
  };

  // A Google Doc's editor draws its text on a canvas, so its page holds only
  // the ruler and menus. The Doc's plain view has the text, and fetched from
  // the page it opens with the reader's Google login, so a private Doc saves too.
  async function googleDocText() {
    const doc = location.href.match(/^https:\/\/docs\.google\.com\/document\/(?:u\/\d+\/)?d\/[\w-]{25,}/);
    if (!doc) return null;
    try {
      const response = await (globalThis.content?.fetch ?? fetch)(`${doc[0]}/mobilebasic`, { credentials: "include" });
      const html = response.ok ? await response.text() : "";
      return html.includes('class="doc-content') ? html : null;
    } catch {
      return null;
    }
  }

  ext.runtime.onMessage.addListener((message) => {
    if (message.type === "result") render(message);
  });

  let host, timer;

  function render(result) {
    host?.remove();
    host = document.createElement("div");
    host.setAttribute("data-texthyper", "");
    host.style.cssText = "all: initial; position: fixed; top: 16px; right: 16px; z-index: 2147483647;";
    const shadow = host.attachShadow({ mode: "open" });
    const style = document.createElement("style");
    style.textContent = STYLE;
    const card = document.createElement("div");
    card.className = "card";
    shadow.append(style, card);
    (document.body || document.documentElement).append(host);

    if (result.state === "saved") saved(card, result);
    else failed(card, result.error);
  }

  function saved(card, { article, server }) {
    card.innerHTML = `
      <div class="top">
        <svg class="mark" viewBox="-12 186 1048 662" aria-hidden="true"><g transform="translate(0,1024) scale(1,-1)"><path class="stroke" d="M833 746 l-19 0 -1 -93 0 -92 -8 0 c-6 -1 -54 -2 -62 -2 l-2 0 -2 17 c-6 86 -26 131 -66 147 -6 3 -8 3 -18 3 -10 0 -54 -2 -68 -4 l-5 0 0 -136 0 -136 10 3 c18 5 34 8 60 11 14 1 36 4 48 6 29 4 36 5 64 7 29 1 38 3 66 9 39 10 50 11 76 6 l18 -3 15 8 c43 21 69 61 72 108 l1 18 -4 16 c-11 58 -55 96 -118 106 -17 2 -19 2 -57 1z M367 720 c-16 -2 -64 -8 -65 -9 -3 0 -14 -13 -19 -22 -15 -24 -24 -62 -28 -114 -1 -9 -2 -16 -2 -16 0 -1 -61 1 -71 2 -1 0 -1 29 -1 65 l0 64 -18 0 c-10 -1 -28 -2 -40 -3 l-23 -3 -15 -8 c-42 -21 -68 -60 -72 -107 l-1 -17 4 -17 c9 -48 41 -83 86 -98 l17 -6 16 4 c51 10 81 12 121 7 25 -3 46 -2 72 1 16 2 68 3 80 2 l5 -1 0 137 c0 93 0 138 -1 139 -2 1 -37 1 -45 0z"/><path fill="currentColor" d="M182 688 l0 -127 16 0 c9 -1 25 -1 36 -2 l20 0 0 12 c5 84 27 135 65 152 14 6 18 6 57 7 l37 0 0 -217 0 -217 -3 -5 c-7 -14 -26 -21 -59 -24 l-11 0 0 -34 0 -33 158 0 158 0 0 33 0 34 -15 1 c-32 2 -48 9 -56 23 l-2 5 -1 217 0 217 36 0 c34 -1 37 -1 44 -3 47 -13 71 -58 77 -143 1 -8 1 -17 2 -20 l0 -5 19 0 c10 1 26 1 35 2 l17 0 0 127 0 126 -315 0 -315 0 0 -126z"/></g></svg>
        <div class="text"><div class="status">Saved</div><div class="title"></div></div>
        <button class="close" title="Dismiss">×</button>
      </div>
      <div class="actions">
        <button data-action="tag"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"><path d="M9.568 3H5.25A2.25 2.25 0 0 0 3 5.25v4.318c0 .597.237 1.17.659 1.591l9.581 9.581c.699.699 1.78.872 2.607.33a18.095 18.095 0 0 0 5.223-5.223c.542-.827.369-1.908-.33-2.607L11.16 3.66A2.25 2.25 0 0 0 9.568 3Z"/><path d="M6 6h.008v.008H6V6Z"/></svg><span>Tag</span></button>
        <button data-action="move"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"><path d="M2.25 12.75V12A2.25 2.25 0 0 1 4.5 9.75h15A2.25 2.25 0 0 1 21.75 12v.75m-8.69-6.44-2.12-2.12a1.5 1.5 0 0 0-1.061-.44H4.5A2.25 2.25 0 0 0 2.25 6v12a2.25 2.25 0 0 0 2.25 2.25h15A2.25 2.25 0 0 0 21.75 18V9a2.25 2.25 0 0 0-2.25-2.25h-5.379a1.5 1.5 0 0 1-1.06-.44Z"/></svg><span>Move</span></button>
        <button data-action="archive"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"><path d="m20.25 7.5-.625 10.632a2.25 2.25 0 0 1-2.247 2.118H6.622a2.25 2.25 0 0 1-2.247-2.118L3.75 7.5M10 11.25h4M3.375 7.5h17.25c.621 0 1.125-.504 1.125-1.125v-1.5c0-.621-.504-1.125-1.125-1.125H3.375c-.621 0-1.125.504-1.125 1.125v1.5c0 .621.504 1.125 1.125 1.125Z"/></svg><span>Archive</span></button>
      </div>
      <div class="panel" hidden></div>
      <a class="open" target="_blank" rel="noopener">Open in Texthyper</a>`;
    card.querySelector(".title").textContent = article.title || article.url;
    card.querySelector(".open").href = `${server}/articles/${article.id}`;
    card.querySelector(".close").onclick = dismiss;
    const panel = card.querySelector(".panel");
    const status = card.querySelector(".status");

    card.querySelector("[data-action=tag]").onclick = () => {
      hold();
      panel.hidden = false;
      panel.innerHTML = `<form class="tags"><input type="text" placeholder="Tags, comma separated" autocomplete="off"><button type="submit">Add</button></form>`;
      const input = panel.querySelector("input");
      input.value = (article.tags || []).join(", ");
      input.focus();
      panel.querySelector("form").onsubmit = async (event) => {
        event.preventDefault();
        const tags = input.value.split(",").map((t) => t.trim()).filter(Boolean);
        const updated = await send({ type: "tags", id: article.id, tags });
        if (updated.error) return note(updated.error);
        article.tags = updated.tags;
        status.textContent = tags.length ? `Tagged ${tags.join(", ")}` : "Tags removed";
        panel.hidden = true;
        release();
      };
    };

    card.querySelector("[data-action=move]").onclick = async () => {
      hold();
      panel.hidden = false;
      panel.innerHTML = `<div class="muted">Loading folders…</div>`;
      const folders = await send({ type: "folders" });
      if (folders.error) return note(folders.error);
      panel.innerHTML = "";
      const list = document.createElement("div");
      list.className = "folders";
      const moveTo = async (folder) => {
        const updated = await send({ type: "move", id: article.id, folderId: folder.id });
        if (updated.error) return note(updated.error);
        article.folder_id = updated.folder_id;
        status.textContent = folder.id ? `Moved to ${folder.name}` : "Moved to Home";
        panel.hidden = true;
        release();
      };
      for (const folder of [{ id: null, name: "Home" }, ...folders]) {
        const button = document.createElement("button");
        button.type = "button";
        button.textContent = folder.name;
        if ((article.folder_id ?? null) === folder.id) button.classList.add("current");
        button.onclick = () => moveTo(folder);
        list.append(button);
      }

      // A folder that does not exist yet: name it here and the article goes in.
      const form = document.createElement("form");
      form.className = "tags new-folder";
      form.innerHTML = `<input type="text" placeholder="New folder" maxlength="100" autocomplete="off"><button type="submit">Create</button>`;
      const input = form.querySelector("input");
      form.onsubmit = async (event) => {
        event.preventDefault();
        const name = input.value.trim();
        if (!name) return;
        const existing = folders.find((folder) => folder.name.toLowerCase() === name.toLowerCase());
        const folder = existing ?? (await send({ type: "create-folder", name }));
        if (folder.error) return note(folder.error);
        moveTo(folder);
      };
      panel.append(list, form);
      if (!folders.length) input.focus();
    };

    card.querySelector("[data-action=archive]").onclick = async () => {
      hold();
      const updated = await send({ type: "archive", id: article.id });
      if (updated.error) return note(updated.error);
      status.textContent = "Archived";
      card.querySelector("[data-action=archive]").disabled = true;
      release();
    };

    function note(message) {
      panel.hidden = false;
      panel.innerHTML = `<div class="error"></div>`;
      panel.firstChild.textContent = message;
    }

    card.addEventListener("mouseenter", hold);
    card.addEventListener("mouseleave", release);
    release();
  }

  function failed(card, error) {
    card.classList.add("failed");
    card.innerHTML = `
      <div class="top">
        <span class="mark bad">!</span>
        <div class="text"><div class="status">Could not save</div><div class="title"></div></div>
        <button class="close" title="Dismiss">×</button>
      </div>`;
    card.querySelector(".title").textContent = error || "Something went wrong";
    card.querySelector(".close").onclick = dismiss;
    timer = setTimeout(dismiss, 6000);
  }

  function hold() {
    clearTimeout(timer);
  }

  function release() {
    hold();
    timer = setTimeout(dismiss, 4500);
  }

  function dismiss() {
    hold();
    host?.remove();
    host = null;
  }

  function send(message) {
    return new Promise((resolve) => ext.runtime.sendMessage(message, (response) => resolve(response ?? { error: "No response" })));
  }

  // The web app's colours. Its fonts would have to be exposed to every page, so the card uses the system's.
  const STYLE = `
    :host { all: initial; }
    * { box-sizing: border-box; }
    .card {
      --canvas: #ffffff; --surface: #f5f5f5; --ink: #111111; --ink-soft: #333333; --muted: #666666; --line: #e5e5e5; --edge: rgba(0,0,0,.06); --stroke: #fae179; --red: #b91c1c;
      width: 320px; background: var(--canvas); color: var(--ink); border: 1px solid var(--edge); border-radius: 16px;
      box-shadow: 0 1px 2px rgba(0,0,0,.05), 0 16px 40px -12px rgba(0,0,0,.22);
      font: 500 15px/1.4 ui-sans-serif, system-ui, -apple-system, "Segoe UI", Helvetica, Arial, sans-serif; letter-spacing: -.005em;
      padding: 16px;
    }
    @media (prefers-color-scheme: dark) {
      .card { --canvas: #262626; --surface: #333333; --ink: #f0f0f0; --ink-soft: #cacaca; --muted: #9c9c9c; --line: #404040; --edge: rgba(255,255,255,.08); --stroke: rgba(250,225,121,.3); --red: #f87171; }
    }
    @media (prefers-reduced-motion: no-preference) { .card { animation: in .18s ease-out; } }
    @keyframes in { from { opacity: 0; transform: translateY(-6px); } to { opacity: 1; transform: none; } }
    button { font: inherit; letter-spacing: inherit; color: inherit; cursor: pointer; }
    button:focus-visible, a:focus-visible { outline: 2px solid var(--ink); outline-offset: 2px; }
    .top { display: flex; align-items: flex-start; gap: 12px; }
    .mark { flex: none; width: 38px; height: 24px; }
    .stroke { fill: var(--stroke); }
    .mark.bad { width: 24px; border-radius: 50%; background: var(--red); color: var(--canvas); display: grid; place-items: center; font-size: 14px; font-weight: 600; }
    .text { flex: 1; min-width: 0; }
    .status { font-weight: 600; line-height: 24px; letter-spacing: -.01em; }
    .title { margin-top: 2px; font: 600 16px/1.3 Literata, Charter, Georgia, "Times New Roman", serif; letter-spacing: -.01em; display: -webkit-box; -webkit-box-orient: vertical; -webkit-line-clamp: 2; overflow: hidden; overflow-wrap: anywhere; }
    .failed .title { font: inherit; font-size: 14px; color: var(--ink-soft); -webkit-line-clamp: 4; }
    .close { flex: none; width: 28px; height: 28px; margin: -2px -6px 0 0; padding: 0; border: 0; border-radius: 50%; background: none; color: var(--muted); font-size: 20px; line-height: 1; }
    .close:hover { color: var(--ink); background: var(--surface); }
    .actions { display: flex; gap: 8px; margin-top: 16px; }
    .actions button { flex: 1; display: flex; align-items: center; justify-content: center; gap: 6px; border: 1px solid var(--line); border-radius: 999px; background: none; padding: 7px 4px; font-size: 14px; }
    .actions button:hover { background: var(--surface); }
    .actions button:disabled { opacity: .5; cursor: default; }
    .actions svg { width: 17px; height: 17px; flex: none; }
    .panel { margin-top: 12px; }
    .tags { display: flex; gap: 8px; }
    .panel input { flex: 1; min-width: 0; border: 1px solid var(--line); border-radius: 12px; padding: 7px 11px; font: inherit; font-weight: 400; background: none; color: inherit; }
    .panel input::placeholder { color: var(--muted); opacity: 1; }
    .panel input:focus { outline: 2px solid var(--ink); outline-offset: -2px; }
    .tags button { border: 0; border-radius: 999px; background: var(--ink); color: var(--canvas); padding: 0 16px; font-size: 14px; }
    .tags button:hover { opacity: .85; }
    .folders { display: flex; flex-direction: column; max-height: 180px; overflow: auto; margin: 0 -6px; }
    .folders button { text-align: left; border: 0; background: none; padding: 7px 10px; border-radius: 8px; }
    .folders button:hover { background: var(--surface); }
    .folders button.current { font-weight: 600; background: var(--surface); }
    .new-folder { margin-top: 8px; }
    .muted { color: var(--muted); font-size: 14px; padding: 4px 0; }
    .error { color: var(--red); font-size: 14px; }
    .open { display: inline-block; margin-top: 14px; font-size: 14px; color: var(--ink-soft); text-decoration: underline; text-decoration-color: var(--line); text-underline-offset: 3px; }
    .open:hover { color: var(--ink); text-decoration-color: currentColor; }
  `;
})();
