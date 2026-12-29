// Draws each shelf's covers (app/assets/images/shelves/<slug>/*.webp) and
// share image (public/og-image-shelf-<slug>.png) from config/shelves.yml,
// which says how to run it. The covers echo the type and layout of each
// author's site, without logos; the share image shows their spines. They're images because their fonts ship with
// macOS only, so draw them on a Mac. Needs ImageMagick for the WebP files.
import fs from "node:fs"
import { execFileSync } from "node:child_process"

const [,, playwright, chrome] = process.argv
const { chromium } = await import(`${playwright}/index.mjs`)
const shelves = JSON.parse(fs.readFileSync(0, "utf8"))
const root = new URL("..", import.meta.url).pathname
const escape = (text) => text.replace(/&/g, "&amp;").replace(/</g, "&lt;")
// The file name Shelf::Item#slug expects.
const slug = (title) => title.normalize("NFKD").toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "")

// Title size by site, and by length so a long title stays inside its cover.
const SCALE = {
  "pmarchive": 1.1,
  "paulgraham": 0.82,
  "andrewchen": 1,
  "andrewchen-substack": 1.08,
  "a16z": 1.3,
  "kk": 1,
  "samaltman": 1.15,
  "playbook": 1.3,
  "stratechery": 1.25,
  "eugenewei": 1.3,
  "naval": 1.2,
  "brianbalfour": 0.8,
  "joelonsoftware": 1.25,
  "abovethecrowd": 1.05,
  "cdixon": 1.1,
  "firstround": 1.05
}
const fit = (length) => length <= 14 ? 1.28 : length <= 22 ? 1.12 : length <= 32 ? 0.96 : length <= 44 ? 0.86 : 0.76

function cover(it) {
  if (!SCALE[it.cover]) throw new Error(`No cover style "${it.cover}" for ${it.title}`)
  const h3 = `<h3 style="--k:${(fit(it.title.length) * SCALE[it.cover]).toFixed(2)}">${escape(it.title).replace("/", "/<wbr>")}</h3>`
  const body = {
    'pmarchive': `<div class="series">The Pmarca Guide to Startups</div><div class="part">Part 4</div>${h3}<div class="by">Marc Andreessen</div>`,
    'paulgraham': `<i class="nav"></i>${h3}<div class="by">Paul Graham</div>`,
    'andrewchen': `<div class="bar">Andrew Chen</div>${h3}<div class="note">andrewchen.com</div>`,
    'andrewchen-substack': `${h3}<div class="by"><span>Andrew Chen</span><i></i></div>`,
    'a16z': `${h3}<div class="by">${it.author}</div>`,
    'kk': `<div class="side">${[70, 100, 55, 85, 62, 94, 48, 78, 66, 90, 58].map(w => `<i style="width:${w}%"></i>`).join('')}</div><div class="panel">${h3}<div class="by">Kevin Kelly</div></div>`,
    'samaltman': `<div class="hd">Sam Altman</div>${h3}`,
    'playbook': `${h3}<div class="by">Written by Sam Altman</div><div class="parts">The Idea · A Great Team<br>A Great Product · Great Execution</div>`,
    'stratechery': `<div class="band">Ben Thompson</div>${h3}<div class="date">July 21, 2015</div>`,
    'eugenewei': `<div class="mast"><i></i><span>Eugene Wei</span><i></i></div>${h3}<div class="date">February 19, 2019</div>`,
    'naval': `<div class="name">Naval</div>${h3}<div class="dom">nav.al</div>`,
    'brianbalfour': `<div class="mast">Brian Balfour</div>${h3}<div class="rule"></div>`,
    'joelonsoftware': `<div class="side">Joel<br>Spolsky</div><div class="main"><div class="date">June 12, 2002</div>${h3}</div>`,
    'abovethecrowd': `<i class="bar"></i>${h3}<div class="sub">The Keys to the 10X Revenue Club</div><div class="by">By Bill Gurley</div>`,
    'cdixon': `<div class="name">Chris Dixon</div><div class="date">2010.01.03</div>${h3}`,
    'firstround': `<i class="tab"></i>${h3}<div class="by"><span>Rahul Vohra<br><em>First Round Review</em></span><i></i></div>`
  }[it.cover]
  return `<div class="cv ${it.cover}"><span class="in">${body}</span></div>`
}

const COVERS = `
.cv{display:block;position:relative;aspect-ratio:3/4;container-type:inline-size;overflow:hidden;background:#fff;color:#111;text-decoration:none;}
.cv .in{position:absolute;inset:0;display:flex;flex-direction:column;padding:9cqw;text-align:left}
.cv h3{margin:0;font-size:calc(10.5cqw*var(--k));line-height:1.12;font-weight:400;overflow-wrap:break-word;text-wrap:balance}
.cv i{display:block;font-style:normal}
.pmarchive{font-family:"Avenir Next",Avenir,"Helvetica Neue",sans-serif}
.pmarchive .series{font-size:4.3cqw;font-weight:600;color:#e07a2f}
.pmarchive .part{margin-top:16cqw;font-size:10cqw;line-height:1.1;color:#9a9a9a}
.pmarchive h3{color:#333;margin-top:1cqw}
.pmarchive .by{margin-top:auto;font-size:4.6cqw;color:#8a8a8a}
.paulgraham{font-family:Verdana,Geneva,sans-serif}
.paulgraham .in{padding-left:24cqw;padding-top:14cqw}
.paulgraham .nav{position:absolute;left:9cqw;top:14.5cqw;width:7cqw;height:7cqw;background:#ff9922}
.paulgraham h3{font-weight:700;color:#7a0e0e;line-height:1.18}
.paulgraham .by{margin-top:5cqw;font-size:4.4cqw;color:#999}
.andrewchen{font-family:"Helvetica Neue",Helvetica,Arial,sans-serif}
.andrewchen .bar{align-self:flex-start;background:#000;color:#fff;font-weight:700;font-size:6.6cqw;line-height:1;padding:3cqw 4cqw;letter-spacing:-.01em}
.andrewchen h3{font-weight:700;margin-top:10cqw}
.andrewchen .note{margin-top:auto;border:1px solid #f5a623;background:#fff8dc;color:#d98200;font-size:4.2cqw;line-height:1;padding:3cqw;text-align:center}
.andrewchen-substack{font-family:system-ui,-apple-system,"Helvetica Neue",sans-serif}
.andrewchen-substack h3{font-weight:800;letter-spacing:-.02em;margin-top:12cqw;line-height:1.08}
.andrewchen-substack .by{margin-top:auto;display:flex;align-items:center;justify-content:space-between;border-top:1px solid #e0e0e0;border-bottom:1px solid #e0e0e0;padding:3.6cqw 0;font-size:4.8cqw;font-weight:600}
.andrewchen-substack .by i{width:15cqw;height:6cqw;border-radius:2cqw;background:#000}
.a16z{background:#f3f0e7;font-family:Baskerville,"Baskerville Old Face","Hoefler Text",Georgia,serif}
.a16z .in{text-align:center;align-items:center}
.a16z h3{color:#1e1e1e;margin-top:26cqw;line-height:1.05}
.a16z .by{margin-top:6cqw;font:500 4.2cqw/1.2 "Helvetica Neue",Helvetica,Arial,sans-serif;color:#555}
.kk{font-family:"Helvetica Neue",Helvetica,Arial,sans-serif}
.kk .in{padding:8cqw 6cqw 8cqw 5cqw;flex-direction:row;gap:4cqw}
.kk .side{width:15cqw;padding-top:8cqw;display:flex;flex-direction:column;align-items:flex-end;gap:2.6cqw}
.kk .side i{height:.9cqw;background:#e2001a}
.kk .panel{flex:1;min-width:0;border:1px solid #b8b8b8;padding:5cqw;display:flex;flex-direction:column}
.kk h3{font-weight:700;color:#e2001a}
.kk .by{margin-top:4cqw;font-size:4.4cqw;font-style:italic;color:#333}
.samaltman{font-family:"Helvetica Neue",Helvetica,Arial,sans-serif}
.samaltman .hd{font-family:Georgia,serif;font-size:8.4cqw;line-height:1.1;color:#222;padding-bottom:5cqw;border-bottom:1px solid #ddd}
.samaltman h3{color:#2f6fb5;margin-top:9cqw;line-height:1.16}
.playbook{font-family:"Helvetica Neue",Helvetica,Arial,sans-serif}
.playbook .in{text-align:center;align-items:center}
.playbook h3{font-family:"Avenir Next Condensed","Arial Narrow",sans-serif;font-weight:600;color:#f26522;margin-top:20cqw;line-height:1}
.playbook .by{margin-top:6cqw;font-size:4.2cqw;font-weight:700;color:#222}
.playbook .parts{margin-top:auto;font-size:3.9cqw;line-height:1.5;color:#666}
.stratechery{font-family:"Gill Sans","Gill Sans MT","Helvetica Neue",sans-serif}
.stratechery .band{margin:-9cqw -9cqw 0;padding:8cqw 9cqw;background:#fdebd0;font-family:Rockwell,"Rockwell Nova",Georgia,serif;font-size:5cqw;line-height:1;letter-spacing:.16em;text-transform:uppercase;color:#c2630a}
.stratechery h3{font-weight:300;color:#333;margin-top:12cqw;line-height:1.08}
.stratechery .date{margin-top:4cqw;font-size:4.4cqw;color:#9a9a9a}
.eugenewei{font-family:"Avenir Next Condensed","Arial Narrow",sans-serif}
.eugenewei .in{text-align:center}
.eugenewei .mast{display:flex;align-items:center;gap:3cqw;font-weight:700;font-size:6cqw;line-height:1;letter-spacing:.06em;text-transform:uppercase}
.eugenewei .mast i{flex:1;height:1px;background:#bbb}
.eugenewei h3{font-weight:600;margin-top:20cqw;line-height:1.1}
.eugenewei .date{margin-top:auto;border-top:1px solid #d5d5d5;padding-top:4cqw;font:500 3.6cqw/1 "Helvetica Neue",Helvetica,Arial,sans-serif;letter-spacing:.14em;text-transform:uppercase;color:#8a8a8a}
.naval{font-family:"Helvetica Neue",Helvetica,Arial,sans-serif}
.naval .name{font:700 6.4cqw/1 Menlo,"Courier New",monospace;color:#e8323c}
.naval h3{font-weight:700;letter-spacing:-.01em;margin-top:18cqw}
.naval .dom{margin-top:auto;font:400 4.2cqw/1 Menlo,"Courier New",monospace;color:#8a8a8a}
.brianbalfour{font-family:"Helvetica Neue",Helvetica,Arial,sans-serif}
.brianbalfour .mast{font-weight:700;font-size:5.4cqw;line-height:1;letter-spacing:.03em;text-transform:uppercase;padding-bottom:4cqw;border-bottom:1px solid #cfcfcf}
.brianbalfour h3{font-weight:500;text-transform:uppercase;letter-spacing:.12em;line-height:1.5;text-align:center;margin-top:18cqw;color:#222}
.brianbalfour .rule{margin-top:auto;border-top:1px solid #cfcfcf}
.joelonsoftware{font-family:"Avenir Next Condensed","Arial Narrow",sans-serif}
.joelonsoftware .in{padding:0;flex-direction:row}
.joelonsoftware .side{width:27cqw;background:#e6e6e6;padding:9cqw 3cqw 0 4cqw;font-weight:700;font-size:6.2cqw;line-height:1;text-transform:uppercase;color:#222}
.joelonsoftware .main{flex:1;min-width:0;padding:10cqw 6cqw}
.joelonsoftware .date{font:500 3.4cqw/1 "Helvetica Neue",Helvetica,Arial,sans-serif;letter-spacing:.12em;text-transform:uppercase;color:#888}
.joelonsoftware h3{font-weight:500;color:#333;margin-top:5cqw;line-height:1.02}
.abovethecrowd{font-family:Georgia,"Times New Roman",serif}
.abovethecrowd .bar{margin:-9cqw -9cqw 9cqw;height:3cqw;background:#9cc09c}
.abovethecrowd h3{color:#222;line-height:1.14}
.abovethecrowd .sub{margin-top:4cqw;font-size:5.6cqw;line-height:1.25;color:#555}
.abovethecrowd .by{margin-top:auto;border-top:1px solid #333;padding-top:4cqw;font-size:3.8cqw;line-height:1;letter-spacing:.14em;text-transform:uppercase;color:#333}
.cdixon{background:#fff;font-family:"Iowan Old Style",Palatino,Georgia,serif}
.cdixon .name{font-weight:700;font-size:5.6cqw;line-height:1}
.cdixon .date{margin-top:17cqw;font:400 4cqw/1 Menlo,"Courier New",monospace;color:#8a8a8a}
.cdixon h3{font-weight:700;letter-spacing:-.01em;margin-top:4cqw;line-height:1.1}
.firstround{font-family:"Helvetica Neue",Helvetica,Arial,sans-serif}
.firstround .tab{position:absolute;top:0;left:9cqw;width:7cqw;height:15cqw;background:#111}
.firstround h3{font-weight:700;letter-spacing:-.025em;line-height:1.04;margin-top:20cqw}
.firstround .by{margin-top:auto;display:flex;align-items:flex-end;justify-content:space-between;font-size:4.2cqw;line-height:1.3;font-weight:700}
.firstround .by em{font-style:normal;font-weight:400;color:#777}
.firstround .by i{width:13cqw;height:6cqw;border-radius:3cqw;background:#3ddc97}
`

const LOGO = `<span class="logo"><svg viewBox="12 278 1000 312" preserveAspectRatio="none" aria-hidden="true"><g transform="translate(0,1024) scale(1,-1)"><path d="M829 745 c-22 -1 -703 -58 -708 -59 -32 -5 -61 -23 -75 -44 -2 -3 -5 -6 -6 -7 -4 -2 -19 -12 -23 -16 l-5 -4 0 -55 0 -56 10 -7 c5 -4 12 -8 15 -10 4 -2 6 -5 8 -7 3 -6 16 -19 26 -26 23 -16 46 -22 74 -18 38 6 44 7 64 8 14 0 25 0 42 -1 25 -3 58 -2 83 0 10 1 33 2 64 3 47 1 171 7 191 9 5 1 19 2 30 4 11 2 29 4 42 6 12 1 29 3 39 4 25 4 32 5 58 7 30 3 42 4 65 9 35 8 40 8 72 8 27 1 29 1 36 3 19 6 38 21 48 37 2 3 4 5 4 5 1 0 19 12 24 16 l5 4 0 55 0 56 -3 2 c-4 4 -17 13 -23 17 -3 1 -6 4 -7 7 -5 7 -19 20 -28 26 -30 20 -68 28 -122 24z"/></g></svg><span>Texthyper</span></span>`
const font = (name) => `data:font/woff2;base64,${fs.readFileSync(`${root}app/assets/fonts/${name}`).toString("base64")}`
const BASE = `
@font-face{font-family:"Geist";font-weight:100 900;src:url("${font("geist-latin.woff2")}")}
@font-face{font-family:"Instrument Serif";src:url("${font("instrument-serif-latin.woff2")}")}
*{box-sizing:border-box}
body{margin:0;background:#fff;color:#111;-webkit-font-smoothing:antialiased}`

// The share image shows the shelf from the side. Each site's spine: its title's
// font, then background, ink and band.
const HELVETICA = `"Helvetica Neue",Helvetica,Arial,sans-serif`
const CONDENSED = `"Avenir Next Condensed","Arial Narrow",sans-serif`
const SPINES = {
  "pmarchive": { font: `"Avenir Next",Avenir,${HELVETICA}`, colors: [ "#fff", "#3a3a3a", "#e07a2f" ] },
  "paulgraham": { font: "Verdana,Geneva,sans-serif", weight: 700, scale: .82, colors: [ "#fff", "#7a0e0e", "#ff9922" ] },
  "andrewchen": { font: HELVETICA, weight: 700, colors: [ "#000", "#fff", "#f5a623" ] },
  "andrewchen-substack": { font: `system-ui,-apple-system,${HELVETICA}`, weight: 800, more: "letter-spacing:-.02em", colors: [ "#fff", "#111", "#111" ] },
  "a16z": { font: `Baskerville,"Baskerville Old Face","Hoefler Text",Georgia,serif`, scale: 1.12, colors: [ "#f3f0e7", "#1e1e1e", "#1e1e1e" ] },
  "kk": { font: HELVETICA, weight: 700, colors: [ "#e2001a", "#fff", "#fff" ] },
  "samaltman": { font: HELVETICA, author: "Georgia,serif", colors: [ "#fff", "#2f6fb5", "#2f6fb5" ] },
  "playbook": { font: CONDENSED, weight: 600, scale: 1.2, colors: [ "#f26522", "#fff", "#fff" ] },
  "stratechery": { font: `"Gill Sans","Gill Sans MT",${HELVETICA}`, weight: 300, scale: 1.1, colors: [ "#fdf0dc", "#333", "#ef8a17" ] },
  "eugenewei": { font: CONDENSED, weight: 600, scale: 1.15, colors: [ "#fff", "#111", "#111" ] },
  "naval": { font: HELVETICA, weight: 700, author: `Menlo,"Courier New",monospace`, colors: [ "#fff", "#111", "#e8323c" ] },
  "brianbalfour": { font: HELVETICA, weight: 500, scale: .78, more: "text-transform:uppercase;letter-spacing:.06em", colors: [ "#fff", "#222", "#9aa7b2" ] },
  "joelonsoftware": { font: CONDENSED, weight: 500, scale: 1.2, colors: [ "#e4e4e4", "#333", "#c0392b" ] },
  "abovethecrowd": { font: `Georgia,"Times New Roman",serif`, colors: [ "#fff", "#222", "#8fb996" ] },
  "cdixon": { font: `"Iowan Old Style",Palatino,Georgia,serif`, weight: 700, more: "letter-spacing:-.01em", colors: [ "#fbfaf6", "#111", "#111" ] },
  "firstround": { font: HELVETICA, weight: 700, more: "letter-spacing:-.025em", colors: [ "#111", "#fff", "#3ddc97" ] }
}
// From 0 to 1, by the article's length.
const thickness = (words) => Math.min(1, Math.max(0, Math.log(words / 800) / Math.log(25)))
// Uneven, but the same each time it's drawn.
const uneven = (position, seed) => ((position * 7919 + seed * 104729) % 97) / 96

function spine(it, index) {
  if (!SPINES[it.cover]) throw new Error(`No spine style "${it.cover}" for ${it.title}`)
  const { font, weight = 400, scale = 1, more = "", author = `"Geist",sans-serif`, colors: [ background, ink, band ] } = SPINES[it.cover]
  const long = it.title.length > 34
  const height = (long ? 445 + uneven(index + 1, 3) * 50 : Math.max(385 + uneven(index + 1, 3) * 85, Math.min(495, it.title.length * 9 + 190))) - 105
  const width = 38 + thickness(it.words) * 18 + (long ? 10 : 0)
  return `<li class="${long ? "long" : ""}" style='background:${background};color:${ink};height:${Math.round(height)}px;flex-grow:${Math.round(width)}'><i style="background:${band}"></i><div><b style='font-family:${font};font-weight:${weight};font-size:${(scale * (long ? .86 : 1)).toFixed(2)}em;${more}'>${escape(it.title).replace("/", "/<wbr>")}</b><span style='font-family:${author}'>${escape(it.author)}</span></div></li>`
}

const shareImage = (shelf, avatar) => `<!DOCTYPE html><html lang="en"><style>${BASE}
body{width:1200px;height:630px;overflow:hidden;position:relative;font-family:"Geist"}
h1{position:absolute;left:56px;top:44px;margin:0;font:400 68px/.98 "Instrument Serif";letter-spacing:-.025em;white-space:nowrap}
.who{position:absolute;right:56px;top:52px;margin:0;display:flex;align-items:center;gap:12px;font-weight:500;font-size:28px;line-height:1.5}
.who img{width:42px;height:42px;border-radius:50%}
.logo{position:absolute;right:65px;top:112px;font-weight:600;font-size:30px;letter-spacing:-.02em;line-height:1}
.logo svg{position:absolute;left:-.3em;top:-.08em;height:1.1em;width:calc(100% + .6em);fill:#fae179}
.logo span{position:relative}
ol{position:absolute;inset:auto 0 0;height:400px;margin:0;padding:0 20px;list-style:none;display:flex;align-items:flex-end;border-bottom:12px solid #111}
li{writing-mode:vertical-rl;text-orientation:sideways;flex:1 0 0;min-width:0;margin-left:-1.5px;padding-bottom:14px;display:flex;align-items:center;gap:10px;box-shadow:inset 0 0 0 1.5px #111;border-radius:3px 3px 0 0}
li i{align-self:stretch;height:14px;flex:none;border-bottom:1.5px solid #111;margin:1.5px 1.5px 0;border-radius:2px 2px 0 0}
li div{flex:1;min-height:0;display:flex;align-items:center;justify-content:space-between;gap:10px;font-size:15.5px}
li b{line-height:1.08}
li:not(.long) b{white-space:nowrap}
li span{font-weight:500;font-size:11.5px;line-height:1.2;white-space:nowrap;opacity:.72}
</style><h1>${escape(shelf.title)}</h1><p class="who"><img src="${avatar}">Curated by ${escape(shelf.curator.name)}</p>${LOGO}
<ol>${shelf.items.map(spine).join("")}</ol>`

const browser = await chromium.launch({ executablePath: chrome })
for (const [ name, shelf ] of Object.entries(shelves)) {
  const directory = `${root}app/assets/images/shelves/${name}`
  fs.mkdirSync(directory, { recursive: true })
  const page = await browser.newPage({ viewport: { width: 240, height: 320 }, deviceScaleFactor: 2.5 })
  for (const item of shelf.items) {
    await page.setContent(`<style>${BASE}${COVERS}</style>${cover(item)}`)
    const overflow = await page.evaluate(() => { const box = document.querySelector(".in"); return box.scrollHeight > box.clientHeight + 1 || box.scrollWidth > box.clientWidth + 1 })
    if (overflow) console.warn(`Doesn't fit its cover: ${item.title}`)
    const png = await page.screenshot({ timeout: 10000 })
    execFileSync("magick", [ "png:-", "-define", "webp:lossless=true", `${directory}/${slug(item.title)}.webp` ], { input: png })
  }
  const avatar = `data:image/jpeg;base64,${fs.readFileSync(`${root}app/assets/images/shelves/curators/${shelf.curator.handle}.jpg`).toString("base64")}`
  const share = await browser.newPage({ viewport: { width: 1200, height: 630 }, deviceScaleFactor: 2 })
  await share.setContent(shareImage(shelf, avatar))
  await share.evaluate(() => document.fonts.ready)
  const unfit = await share.evaluate(() => [ ...document.querySelectorAll("li") ].filter((li) => li.scrollHeight > li.clientHeight + 1 || li.scrollWidth > li.clientWidth + 1).map((li) => li.innerText))
  if (unfit.length) console.warn(`Doesn't fit its spine: ${unfit.join(", ")}`)
  await share.screenshot({ path: `${root}public/og-image-shelf-${name}.png` })
}
await browser.close()
