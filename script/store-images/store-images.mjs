// Draws the Google Play images and the Chrome Web Store's promo tiles in the
// homepage's type and yellow, with the App Store's headlines, from raw shots.
//
//   RAW=<folder of shots> node store-images.mjs
//
// RAW holds phone-*.png (1080 x 2400) and tablet-*.png (2560 x 1600) from the
// Android emulator, and web-reader.png (the web reader, 1280 x 800). Needs
// playwright: npm i --no-save playwright && npx playwright install chromium
import { chromium } from "playwright";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const raw = (name) => pathToFileURL(join(resolve(process.env.RAW), `${name}.png`)).href;
const play = (name) => join(here, "../../android/store", `${name}.png`);
const web = (name) => join(here, "../../extensions/store", `${name}.png`);

const phone = (name, theme, headline, image) => ({ path: play(name), width: 1080, height: 1920, theme, headline, image: raw(image), size: 136, top: 84, dx: 110, dy: 400, dw: 860, bezel: 20, radius: 84 });
const tablet = (name, theme, headline, image) => ({ path: play(name), width: 2560, height: 1440, theme, headline, image: raw(image), size: 150, top: 80, dx: 280, dy: 290, dw: 2000, bezel: 28, radius: 44 });

const specs = [
  phone("phone-1-later", "yellow", "Save articles\nto read later.", "phone-list"),
  phone("phone-2-page", "", "A clean page\nto read on.", "phone-text"),
  phone("phone-3-ideas", "", "Keep the ideas\nthat stay with you.", "phone-reader"),
  phone("phone-4-notes", "", "Write down what\nyou think of them.", "phone-notes"),
  // The card is at the bottom, so the whole phone shows.
  { ...phone("phone-5-save", "", "Save from\nanywhere.", "phone-share"), dx: 195, dw: 690, dy: 395, bezel: 16, radius: 68 },
  phone("phone-6-offline", "black", "Read offline,\nday or night.", "phone-dark"),
  tablet("tablet-1-later", "yellow", "Save articles to read later.", "tablet-reader"),
  tablet("tablet-2-ideas", "", "Keep the ideas that stay with you.", "tablet-notes"),
  tablet("tablet-3-offline", "black", "Read offline, day or night.", "tablet-dark"),
  { path: play("feature-1024x500"), width: 1024, height: 500, theme: "yellow", headline: "Save articles\nto read later.", image: raw("phone-reader"), size: 92, top: 208, left: 64, dx: 660, dy: 56, dw: 300, bezel: 8, radius: 34, logoSize: 32, logoTop: 124 },
  { path: web("promo-marquee-1400x560"), width: 1400, height: 560, theme: "yellow", headline: "Save articles\nto read later.", image: raw("web-reader"), size: 104, top: 230, left: 80, dx: 640, dy: 90, dw: 860, bezel: 10, radius: 16, logoSize: 36, logoTop: 140 },
  { path: web("promo-small-440x280"), width: 440, height: 280, theme: "yellow", headline: "Save articles\nto read later.", size: 66, top: 106, left: 40, logoSize: 24, logoTop: 54 },
];

// The README's header (docs/readme-hero.png) is the same drawing with the iPhone
// Duo's inner screen mid page turn (ios/AppStore/screenshots/duo-inner/07-page-turn.png)
// as its image, headline "A clean page\nto read on.": 1400 x 560 at 2x, yellow,
// size 104, top 230, left 80, dx 670, dy 48, dw 650, bezel 9, radius 26,
// logoSize 36, logoTop 140, then scaled to 2100 wide. The shot is taken with a
// finger held partway through a turn (axe batch: touch --down steps, then a
// sleep). The hinge's crease, which a simulator doesn't show, is drawn down the
// middle of it: black at up to 10% opacity, 1 pt wide with a faint 6 pt shadow,
// fading out over the top and bottom 350 px.

const browser = await chromium.launch();
const page = await browser.newPage();
for (const { path, ...spec } of specs) {
  await page.setViewportSize({ width: spec.width, height: spec.height });
  await page.goto("about:blank");
  await page.goto(pathToFileURL(join(here, "store-images.html")).href + "#" + encodeURIComponent(JSON.stringify(spec)));
  await page.waitForFunction("window.ready === true");
  await page.screenshot({ path });
  console.log(path);
}
await browser.close();
