// Draws each stack's share image (public/og-image-stack-<slug>.png): its books
// on a shelf, seen from the side, titles in the faces the page uses
// (.stack-face-* in app/assets/tailwind/application.css). config/stacks.yml
// says how to run it.
import fs from "node:fs"

const [,, playwright, chrome] = process.argv
const { chromium } = await import(`${playwright}/index.mjs`)
const { stacks, stack_sites: sites } = JSON.parse(fs.readFileSync(0, "utf8"))
const root = new URL("..", import.meta.url).pathname
const escape = (text) => text.replace(/&/g, "&amp;").replace(/</g, "&lt;")

// The page's faces, sized for a spine.
const FACES = {
  "sans": "font-weight:400",
  "sans-medium": "font-weight:600;letter-spacing:-.01em",
  "sans-bold": "font-weight:700;letter-spacing:-.01em",
  "sans-tight": "font-weight:700;letter-spacing:-.035em",
  "caps": "font-size:.8em;font-weight:500;letter-spacing:.06em;text-transform:uppercase",
  "serif": `font-family:"Instrument Serif";font-size:1.3em;font-weight:400`,
  "book": `font-family:"Literata";font-weight:400`,
  "book-bold": `font-family:"Literata";font-weight:600;letter-spacing:-.01em`,
}

function title(it, size = 1) {
  if (!sites[it.site]) throw new Error(`No look for the site "${it.site}" of ${it.title}`)
  return `<b style='font-size:${size}em'><span style='${FACES[sites[it.site].face]}'>${escape(it.title).replace("/", "/<wbr>")}</span></b>`
}

const LOGO = `<span class="logo"><svg viewBox="12 278 1000 312" preserveAspectRatio="none" aria-hidden="true"><g transform="translate(0,1024) scale(1,-1)"><path d="M829 745 c-22 -1 -703 -58 -708 -59 -32 -5 -61 -23 -75 -44 -2 -3 -5 -6 -6 -7 -4 -2 -19 -12 -23 -16 l-5 -4 0 -55 0 -56 10 -7 c5 -4 12 -8 15 -10 4 -2 6 -5 8 -7 3 -6 16 -19 26 -26 23 -16 46 -22 74 -18 38 6 44 7 64 8 14 0 25 0 42 -1 25 -3 58 -2 83 0 10 1 33 2 64 3 47 1 171 7 191 9 5 1 19 2 30 4 11 2 29 4 42 6 12 1 29 3 39 4 25 4 32 5 58 7 30 3 42 4 65 9 35 8 40 8 72 8 27 1 29 1 36 3 19 6 38 21 48 37 2 3 4 5 4 5 1 0 19 12 24 16 l5 4 0 55 0 56 -3 2 c-4 4 -17 13 -23 17 -3 1 -6 4 -7 7 -5 7 -19 20 -28 26 -30 20 -68 28 -122 24z"/></g></svg><span>Texthyper</span></span>`
const font = (name) => `data:font/woff2;base64,${fs.readFileSync(`${root}app/assets/fonts/${name}`).toString("base64")}`
const BASE = `
@font-face{font-family:"Geist";font-weight:100 900;src:url("${font("geist-latin.woff2")}")}
@font-face{font-family:"Instrument Serif";src:url("${font("instrument-serif-latin.woff2")}")}
@font-face{font-family:"Literata";font-weight:400 600;src:url("${font("literata-latin.woff2")}")}
*{box-sizing:border-box}
body{margin:0;background:#fff;color:#111;-webkit-font-smoothing:antialiased}`

// From 0 to 1, by the article's length.
const thickness = (words) => Math.min(1, Math.max(0, Math.log(words / 800) / Math.log(25)))
// Uneven, but the same each time it's drawn.
const uneven = (position, seed) => ((position * 7919 + seed * 104729) % 97) / 96

function spine(it, index) {
  const { background, ink, band, author_font: font = `"Geist",sans-serif` } = sites[it.site]
  const long = it.title.length > 34
  const height = (long ? 445 + uneven(index + 1, 3) * 50 : Math.max(385 + uneven(index + 1, 3) * 85, Math.min(495, it.title.length * 9 + 190))) - 105
  const width = 38 + thickness(it.words) * 18 + (long ? 10 : 0)
  return `<li class="${long ? "long" : ""}" style='background:${background};color:${ink};height:${Math.round(height)}px;flex-grow:${Math.round(width)}'><i style="background:${band}"></i><div>${title(it, long ? .86 : 1)}<span style='font-family:${font}'>${escape(it.author)}</span></div></li>`
}

// An X post shows the whole share image, a DM only the middle of it, about
// 3:2. The title and the curator stay inside that; the books may run off.
const SAFE = 140
const shareImage = (stack, avatar) => `<!DOCTYPE html><html lang="en"><style>${BASE}
body{width:1200px;height:630px;overflow:hidden;position:relative;font-family:"Geist"}
header{position:absolute;inset:40px ${SAFE}px auto;display:flex;flex-direction:column;align-items:center;gap:22px}
h1{margin:0;font:400 68px/.98 "Instrument Serif";letter-spacing:-.025em;white-space:nowrap}
header div{display:flex;align-items:center;gap:36px}
.who{margin:0;display:flex;align-items:center;gap:12px;font-weight:500;font-size:28px;line-height:1.5}
.who img{width:42px;height:42px;border-radius:50%}
.logo{position:relative;font-weight:600;font-size:30px;letter-spacing:-.02em;line-height:1}
.logo svg{position:absolute;left:-.3em;top:-.08em;height:1.1em;width:calc(100% + .6em);fill:#fae179}
.logo span{position:relative}
ol{position:absolute;inset:auto 0 0;height:400px;margin:0;padding:0 20px;list-style:none;display:flex;align-items:flex-end;border-bottom:12px solid #111}
li{writing-mode:vertical-rl;text-orientation:sideways;flex:1 0 0;min-width:0;margin-left:-1.5px;padding-bottom:14px;display:flex;align-items:center;gap:10px;box-shadow:inset 0 0 0 1.5px #111;border-radius:3px 3px 0 0}
li i{align-self:stretch;height:14px;flex:none;border-bottom:1.5px solid #111;margin:1.5px 1.5px 0;border-radius:2px 2px 0 0}
li div{flex:1;min-height:0;display:flex;align-items:center;justify-content:space-between;gap:10px;font-size:15.5px}
li b{line-height:1.08;font-weight:inherit}
li:not(.long) b{white-space:nowrap}
li div>span{font-weight:500;font-size:11.5px;line-height:1.2;white-space:nowrap;opacity:.72}
</style><header><h1>${escape(stack.title)}</h1><div><p class="who"><img src="${avatar}">Curated by ${escape(stack.curator.name)}</p>${LOGO}</div></header>
<ol>${stack.items.map(spine).join("")}</ol>`

const browser = await chromium.launch({ executablePath: chrome })
for (const [ name, stack ] of Object.entries(stacks)) {
  const avatar = `data:image/jpeg;base64,${fs.readFileSync(`${root}app/assets/images/stacks/curators/${stack.curator.handle}.jpg`).toString("base64")}`
  const share = await browser.newPage({ viewport: { width: 1200, height: 630 }, deviceScaleFactor: 2 })
  await share.setContent(shareImage(stack, avatar))
  await share.evaluate(() => document.fonts.ready)
  const unfit = await share.evaluate(() => [ ...document.querySelectorAll("li") ].filter((li) => li.scrollHeight > li.clientHeight + 1 || li.scrollWidth > li.clientWidth + 1).map((li) => li.innerText))
  if (unfit.length) console.warn(`Doesn't fit its spine: ${unfit.join(", ")}`)
  if (await share.evaluate(() => document.querySelector("h1").scrollWidth > document.querySelector("header").clientWidth)) console.warn(`Title too wide for a DM: ${stack.title}`)
  await share.screenshot({ path: `${root}public/og-image-stack-${name}.png` })
}
await browser.close()
