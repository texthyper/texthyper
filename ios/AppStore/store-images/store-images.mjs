// Draws the App Store images from the raw simulator shots: the framed iPhone
// and iPad screenshots, the product page header and its video.
//
//   node store-images.mjs [name ...]      all of them, or the named ones
//   NO_VIDEO=1 node store-images.mjs      without the header video
//
// Needs Google Chrome, puppeteer-core (npm i puppeteer-core) and, for the
// video, ffmpeg.
import puppeteer from "puppeteer-core";
import { mkdirSync, rmSync } from "node:fs";
import { spawnSync } from "node:child_process";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const raw = process.env.RAW ? resolve(process.env.RAW) : join(here, "../screenshots");
const out = process.env.OUT ? resolve(process.env.OUT) : join(here, "out");
const only = process.argv.slice(2);
const url = (p) => pathToFileURL(join(raw, p)).href;

// Francis Bacon, Of Studies (1625), as on the login page. The marked lines fit
// the header's art safe area (1646 × 661 in the middle); the rest fades out.
const bacon = [
  "them, and above them, won by",
  "observation. Read not to contradict",
  "and confute; nor to believe and take",
  "for granted; nor to find talk and",
  "discourse; but to weigh and consider.",
  "[Some books are to be tasted, others]",
  "[to be swallowed, and some few to be]",
  "[chewed and digested;] that is, some",
  "books are to be read only in parts;",
  "others to be read, but not curiously;",
  "and some few to be read wholly, and",
  "with diligence and attention. Some",
  "books also may be read by deputy,",
];

const iphone = (name, theme, headline, image, set = "iphone-6.9") => ({ name: `iphone/${name}`, kind: "iphone", width: 1320, height: 2868, theme, headline, image: url(`${set}/${image}.png`) });
const ipad = (name, theme, headline, image, set = "ipad-13") => ({ name: `ipad/${name}`, kind: "ipad", width: 2752, height: 2064, theme, headline, image: url(`${set}/${image}.png`) });
const duo = (name, kind, theme, headline, image, set) => ({ name: `${kind}/${name}`, kind, ...(kind === "duo-outer" ? { width: 1398, height: 2034 } : { width: 2853, height: 2007 }), theme, headline, image: url(`${set}/${image}.png`) });

const specs = [
  iphone("01-later", "yellow", "Save articles\nto read later.", "01-list"),
  iphone("02-page", "", "A clean page\nto read on.", "04-text-settings"),
  iphone("03-ideas", "", "Keep the ideas\nthat stay with you.", "02-reader"),
  iphone("04-notes", "", "Write down what\nyou think of them.", "06-notes"),
  iphone("05-save", "", "Save from\nanywhere.", "05-share"),
  iphone("06-offline", "black", "Read offline,\nday or night.", "02-reader", "iphone-6.9-dark"),
  ipad("01-later", "yellow", "Save articles to read later.", "02-reader"),
  ipad("02-page", "", "A clean page to read on.", "04-text-settings"),
  ipad("03-ideas", "", "Keep the ideas that stay with you.", "03-highlights"),
  ipad("04-offline", "black", "Read offline, day or night.", "02-reader", "ipad-13-dark"),
  duo("01-later", "duo-outer", "yellow", "Save articles\nto read later.", "01-list", "duo-outer"),
  duo("02-ideas", "duo-outer", "", "Keep the ideas\nthat stay with you.", "02-reader", "duo-outer"),
  duo("03-offline", "duo-outer", "black", "Read offline,\nday or night.", "02-reader", "duo-outer-dark"),
  duo("01-turn", "duo-inner", "yellow", "Turn pages like paper.", "07-page-turn", "duo-inner"),
  duo("02-ideas", "duo-inner", "", "Keep the ideas that stay with you.", "02-reader", "duo-inner"),
  duo("03-offline", "duo-inner", "black", "Read offline, day or night.", "02-reader", "duo-inner-dark"),
  { name: "header", kind: "passage", width: 3840, height: 1646, size: 90, lines: bacon, video: true },
  { name: "search", kind: "search", width: 3840, height: 2560, theme: "yellow", headline: "Save articles\nto read later.", images: [url("iphone-6.9/01-list.png"), url("iphone-6.9/02-reader.png")] },
].filter((s) => !only.length || only.some((o) => s.name.includes(o)));

// The marker is drawn over the passage, stays, and fades, so the last frame
// meets the first. 10 seconds at 30 fps, no sound.
const ease = (t) => (t < 0.5 ? 2 * t * t : 1 - (-2 * t + 2) ** 2 / 2);
async function video(page, spec) {
  const fps = 30, seconds = 10, frames = join(out, "frames");
  rmSync(frames, { recursive: true, force: true });
  mkdirSync(frames, { recursive: true });
  for (let i = 0; i < fps * seconds; i++) {
    const t = i / fps;
    const drawn = ease(Math.max(0, Math.min(1, (t - 1) / 4)));
    const opacity = 1 - Math.max(0, Math.min(1, (t - 8.4) / 1.2));
    await page.evaluate((d, o) => window.frame(d, o), drawn, opacity);
    await page.screenshot({ path: join(frames, `${String(i).padStart(4, "0")}.png`) });
  }
  const file = join(out, `${spec.name}.mp4`);
  const { status } = spawnSync("ffmpeg", ["-y", "-loglevel", "error", "-framerate", String(fps), "-i", join(frames, "%04d.png"), "-c:v", "libx264", "-profile:v", "high", "-crf", "14", "-preset", "slow", "-pix_fmt", "yuv420p", "-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709", "-vf", "scale=out_color_matrix=bt709:out_range=tv:flags=accurate_rnd+full_chroma_int,setparams=color_primaries=bt709:color_trc=bt709:colorspace=bt709", "-movflags", "+faststart", file], { stdio: "inherit" });
  if (status !== 0) throw new Error("ffmpeg failed");
  rmSync(frames, { recursive: true });
  console.log(file);
}

const browser = await puppeteer.launch({ executablePath: "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome", args: ["--allow-file-access-from-files", "--hide-scrollbars"] });
try {
  for (const spec of specs) {
    const page = await browser.newPage();
    await page.setViewport({ width: spec.width, height: spec.height, deviceScaleFactor: 1 });
    await page.goto(pathToFileURL(join(here, "store-images.html")).href + "#" + encodeURIComponent(JSON.stringify(spec)), { waitUntil: "load" });
    await page.waitForFunction("window.ready === true");
    const path = join(out, spec.name + ".png");
    mkdirSync(dirname(path), { recursive: true });
    await page.screenshot({ path });
    console.log(path);
    if (spec.video && !process.env.NO_VIDEO) await video(page, spec);
    await page.close();
  }
} finally {
  await browser.close();
}
