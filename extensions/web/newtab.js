// The new tab page: one of your highlights, at random. The next one is
// fetched while you look at this one and kept in localStorage, so a new tab
// shows a highlight at once instead of waiting on the network.
import { ApiError, ext, request, settings } from "./api.js";

const figure = document.getElementById("highlight");
const another = document.getElementById("another");

function show(section) {
  for (const id of ["highlight", "empty", "signed-out", "offline"]) document.getElementById(id).hidden = id !== section;
  another.hidden = section !== "highlight";
}

let shownId;

function render(highlight) {
  shownId = highlight.id;
  const quote = document.getElementById("quote");
  quote.textContent = highlight.quote.exact;
  quote.dataset.color = highlight.color;
  figure.dataset.length = highlight.quote.exact.length > 400 ? "long" : highlight.quote.exact.length > 160 ? "medium" : "short";
  const comment = document.getElementById("comment");
  comment.textContent = highlight.comment || "";
  comment.hidden = !highlight.comment;
  const article = document.getElementById("article");
  article.textContent = highlight.article.title || highlight.article.url;
  article.href = highlight.link;
  document.getElementById("source").textContent = [highlight.article.author, highlight.article.site_name || highlight.article.domain].filter(Boolean).join(" · ");
  show("highlight");
}

// What the page keeps of a highlight: enough to show it and link to it in
// the article, on the server it came from.
async function fetchHighlight() {
  const { server } = await settings();
  const { id, quote, color, comment, article } = await request("GET", "/api/v1/highlights/random");
  const { title, url, author, site_name, domain } = article;
  return { id, quote, color, comment, article: { title, url, author, site_name, domain }, link: `${server}/articles/${article.id}?highlight=${id}` };
}

function cached() {
  try {
    return JSON.parse(localStorage.getItem("highlight"));
  } catch {
    return null;
  }
}

// Fetches the highlight for the next tab, with one retry when the pick is
// the one on screen.
async function prefetch() {
  let next = await fetchHighlight();
  if (next.id === shownId) next = await fetchHighlight();
  localStorage.setItem("highlight", JSON.stringify(next));
  return next;
}

async function showNext() {
  let highlight = cached();
  if (!highlight || highlight.id === shownId) highlight = await prefetch();
  render(highlight);
  prefetch().catch(fail);
}

function fail(error) {
  if (error instanceof ApiError && error.status === 404) {
    localStorage.removeItem("highlight");
    show("empty");
  } else if (error instanceof ApiError && error.status === 401) {
    localStorage.removeItem("highlight");
    show("signed-out");
  } else if (figure.hidden) {
    show("offline");
  }
}

// The login is checked before the cached highlight shows: in Chrome this page
// is framed by Texthyper New Tab, where its localStorage is not the options
// page's, so logging out there can't clear the cache here.
async function start() {
  const { token, server } = await settings();
  document.getElementById("open-library").href = server;
  if (!token) {
    localStorage.removeItem("highlight");
    return show("signed-out");
  }
  const highlight = cached();
  if (highlight) {
    render(highlight);
    prefetch().catch(fail);
  } else {
    await showNext().catch(fail);
  }
}

another.addEventListener("click", () => showNext().catch(fail));

document.getElementById("log-in").addEventListener("click", () => ext.runtime.openOptionsPage());

for (const button of document.querySelectorAll(".themes button")) {
  button.addEventListener("click", () => {
    localStorage.setItem("theme", button.dataset.theme);
    document.documentElement.dataset.theme = button.dataset.theme;
    markTheme();
  });
}

function markTheme() {
  for (const button of document.querySelectorAll(".themes button")) {
    button.setAttribute("aria-checked", String(button.dataset.theme === document.documentElement.dataset.theme));
  }
}

markTheme();
start();
