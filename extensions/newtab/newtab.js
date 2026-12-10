// Texthyper New Tab only claims the new tab page. What it shows is the
// Texthyper extension's own new tab page (extensions/web/newtab.html), framed
// here, so it runs with that extension's login and storage and nothing has to
// pass between the two. Without the Texthyper extension, the frame would be
// a blocked page: this page asks for it instead.
const TEXTHYPER_ID = "oaomlakimoeckgnjnanonhfgacaklkca";
const page = `chrome-extension://${TEXTHYPER_ID}/newtab.html`;

fetch(page).then(
  () => {
    const frame = document.getElementById("page");
    frame.src = page;
    frame.hidden = false;
  },
  () => {
    document.getElementById("missing").hidden = false;
  }
);
