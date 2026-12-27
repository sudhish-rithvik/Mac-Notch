// node Scripts/site-film/pictures.mjs <folder of SiteScenes' pictures> [name,name] [folder of SiteParts' pictures]: makes
// website/media/stage of them (only those named), and website/media/looks, storage and lock-screen pictures of the parts.
// Wide ones at three pixels to a point, small ones, which the page shows from close by, at all four. Two things the app
// does not draw without a screen are put in here, where it has them: glass buttons, and a real cover in the player.
// Not siri.webp: the app's sample answer has another question (AssistantModel.showSample), which was changed for the picture.
import { chrome, root } from "./chrome.mjs";
import fs from "node:fs"; import path from "node:path";
const from = path.resolve(process.argv[2]), to = path.join(root, "website/media/stage"), data = (f) => "data:image/png;base64," + fs.readFileSync(f).toString("base64");
const WIDE = 3, SMALL = 4;
const PICTURES = {
  ...Object.fromEntries("home home-phone player player-phone shelf shelf-phone search search-phone sum sum-phone zone zone-phone emoji emoji-phone battery battery-phone clipboard timerpage agentask agentedit live agentsall shelfpreview-phone shelfticket-phone set-music set-day set-power set-wide fans live-phone agentsall-phone fans-phone set-power-phone set-music-phone".split(" ").map((n) => [n, WIDE])),
  ...Object.fromEntries("music lyrics airpods volume power low timerdone meeting anchor drop agentwork agentsmany agentdone noise recording volumepill brightness track".split(" ").map((n) => [n, SMALL])),
};
const COVER = ["home", "home-phone", "player", "player-phone", "live", "agentsall", "set-music", "set-wide", "live-phone", "agentsall-phone", "set-music-phone"];
/** Which page the top bar has picked. Its glass is a hole in the picture: it is filled from behind, or moved to where it belongs. */
const PAGE = Object.fromEntries("home home-phone player player-phone battery battery-phone live live-phone agentsall agentsall-phone set-music set-music-phone set-day set-power set-power-phone set-wide fans fans-phone".split(" ").map((n) => [n, 0]));
for (const n of "shelf shelf-phone shelfpreview-phone shelfticket-phone".split(" ")) PAGE[n] = 1;
PAGE.timerpage = 2;
const pick = (n, x = 44 + n * 31) => `<i style="position:absolute;left:${x}px;top:8.300px;width:27px;height:16px;border-radius:8px;background:#5b5b60"></i>`;
const icon = (x, path) => `<svg viewBox="0 0 16 14" style="position:absolute;left:${x}px;top:10.200px;width:14px;height:12.300px;fill:none;stroke:#fff;stroke-width:1.300;stroke-linejoin:round;stroke-linecap:round">${path}</svg>`;
const HOME = icon(50.500, '<path d="M1.400 7.200 8 1.200l6.600 6M3 6v6.800h10V6M6.600 12.600V8.800h2.800v3.800"/>');
const TRAY = icon(81.500, '<path d="M1.200 7.800 3.800 2h8.400l2.600 5.800v4.400a.8.800 0 0 1-.8.800H2a.8.800 0 0 1-.8-.800zM1.200 7.800h4c.2 1.300 1.300 2.200 2.800 2.200s2.600-.9 2.800-2.200h4"/>');
const CLOCK = icon(112.500, '<path d="M8 1.300A5.700 5.700 0 1 1 3.500 3.500M8 1.300v2.200M8 7 5.400 4.600"/>');
const picked = (n) => `<i style="position:absolute;left:43.500px;top:7.800px;width:92px;height:17.400px;background:#141415;border-radius:8.700px"></i>${pick(n)}${HOME}${TRAY}${CLOCK}`;
/** The rows' round buttons: sign, middle, colour */
const ROUND = {
  live: [["cam", 587.2, 215, "go"], ["✕", 547.2, 215], ["stop", 587.2, 255, "red"], ["↗", 587.2, 295], ["✕", 547.2, 335], ["↗", 587.2, 335]],
  agentsall: [["↗", 587.2, 215], ["✕", 547.2, 255], ["↗", 587.2, 255], ["↗", 587.2, 295], ["↗", 587.2, 335]],
  agentdone: [["↗", 407.2, 61]],
};
for (const n of ["live", "agentsall"]) ROUND[n + "-phone"] = ROUND[n].map(([l, x, ...rest]) => [l, x - 144, ...rest]);
/** What the app draws of a part, how many pixels it has to a point, and what the page keeps of it */
const PARTS = {
  ...Object.fromEntries("plain poster glass mono sunny bare".split(" ").map((n) => ["look-" + n, [4, 3, `looks/${n}.webp`]])),
  storage: [2.5, 2, "storage.webp"], "storage-safe": [2.5, 2, "storage-safe.webp"], "customize-button": [3, 2.4, "customize.webp"], lockcard: [4, 4, "stage/lockcard.webp"],
};
// Label, left, top and width in points, green or not
const BUTTONS = {
  agentedit: [["Allow", 391.6, 187.3, 79.8, true], ["Deny", 303.6, 187.3, 77.4], ["✕", 254, 187.3, 39], ["↗", 8.5, 187.3, 39]],
  agentask: [["Allow", 391.6, 138.3, 79.8, true], ["Deny", 303.6, 138.3, 77.4], ["✕", 254, 138.3, 39], ["↗", 8.5, 138.3, 39]],
  meeting: [["Join", 332, 41.7, 70.6, true], ["✕", 283, 41.7, 39]],
};
const SIGNS = { "✕": '<path d="m3 3 10 10M13 3 3 13"/>', "↗": '<path d="M3 13 13 3M5 3h8v8"/>',
  cam: '<rect x=".8" y="3.800" width="9.600" height="8.400" rx="2.200" fill="#fff" stroke="none"/><path d="m11.600 6.900 3-2.200v6.600l-3-2.200z" fill="#fff" stroke-width="1"/>', stop: '<rect x="3.500" y="3.500" width="9" height="9" rx="1.600" fill="#fff" stroke="none"/>' };
const CAMERA = '<svg style="position:absolute;left:39px;top:7px;width:26px;height:18px;background:#000" viewBox="0 0 26 18" fill="#5a9bff"><rect x="1" y="2" width="16" height="14" rx="4"/><path d="m18.500 7.300 4-3c.5-.4 1.200 0 1.200.6v8.200c0 .6-.7 1-1.200.6l-4-3z"/></svg>';

const only = process.argv[3] && process.argv[3] !== "all" ? process.argv[3].split(",") : null;
const c = await chrome(+(process.env.N ?? 0), 660, 400, 4); await c.open("about:blank");
await c.send("Emulation.setDefaultBackgroundColorOverride", { color: { r: 0, g: 0, b: 0, a: 0 } });
await c.run(`document.head.innerHTML = '<style>body{margin:0}#p{position:absolute;top:0;left:0}#p>img{display:block}b{position:absolute;height:39px;border-radius:99px;background:linear-gradient(#2c2c2f,#1e1e20);box-shadow:inset 0 0 0 .8px #ffffff24,inset 0 1px 0 #ffffff26;color:#fff;font:600 16px/39px system-ui;letter-spacing:-.01em;text-align:center}b.go{background:linear-gradient(#3aad58,#2a9147)}b.o{width:30px;height:30px;margin:-15px}b.o svg{width:12.500px;height:12.500px;margin:8.750px auto;stroke-width:2.500}b.red{background:linear-gradient(#e8473d,#c9332a)}b svg{width:15px;height:15px;margin:12px auto;display:block;fill:none;stroke:#fff;stroke-width:2.2;stroke-linecap:round;stroke-linejoin:round}.cover{position:absolute;left:41.750px;top:39.750px;width:136.500px;height:136.500px;border-radius:20px 11.500px 11.500px 20px}</style>'`);
for (const [name, density] of Object.entries(PICTURES)) {
  if (only && !only.includes(name)) continue;
  const file = path.join(from, name + ".png"); if (!fs.existsSync(file)) { console.log(name, "is not there: left as it was"); continue; }
  const over = (BUTTONS[name] ?? []).map(([l, x, y, w, go]) => `<b class="${go ? "go" : ""}" style="left:${x + 24}px;top:${y}px;width:${w}px">${SIGNS[l] ? `<svg viewBox="0 0 16 16">${SIGNS[l]}</svg>` : l}</b>`).join("")
    + (ROUND[name] ?? []).map(([l, x, y, kind = ""]) => `<b class="o ${kind}" style="left:${x}px;top:${y}px"><svg viewBox="0 0 16 16">${SIGNS[l]}</svg></b>`).join("")
    + (name === "meeting" ? CAMERA : "") + (COVER.includes(name) ? `<img class="cover" ${name === "set-wide" ? 'style="width:130.500px;height:130.500px"' : ""} src="${data(path.join(root, "website/media/cover.png"))}">` : "");
  const [w, h] = await c.run(`(async () => { document.body.innerHTML = ${JSON.stringify(`<div id="p">${PAGE[name] === 0 ? pick(0) : PAGE[name] ? pick(0).replace("#5b5b60", "#141415") : ""}<img src="${data(file)}" style="position:relative">${PAGE[name] ? picked(PAGE[name]) : ""}${over}</div>`)}; await Promise.all([...document.images].map((i) => i.decode())); const i = document.querySelector("#p>img"); i.style.width = i.naturalWidth / 4 + "px"; return [i.naturalWidth / 4, i.naturalHeight / 4]; })()`);
  const shot = await c.send("Page.captureScreenshot", { format: "png", captureBeyondViewport: true, clip: { x: 0, y: 0, width: w, height: h, scale: 1 } });
  const webp = await c.run(`(async () => { const i = new Image(); i.src = "data:image/png;base64,${shot.data}"; await i.decode(); const k = document.createElement("canvas"); k.width = ${w * density}; k.height = ${Math.round(h * density)}; const g = k.getContext("2d"); g.imageSmoothingQuality = "high"; g.drawImage(i, 0, 0, k.width, k.height); return k.toDataURL("image/webp", .9).split(",")[1]; })()`);
  const out = path.join(to, (name === "agentask" ? "agentask-whole" : name) + ".webp"); fs.writeFileSync(out, Buffer.from(webp, "base64")); console.log(path.basename(out), w * density + "×" + Math.round(h * density), Math.round(fs.statSync(out).size / 1024) + " KB");
}
// The parts: as they are, and the Storage page's buttons and corner, which need a window of the app's own.
const pill = (x, y, w, text) => `<i style="position:absolute;left:${x}px;top:${y}px;width:${w}px;height:27px;border-radius:99px;background:linear-gradient(#303033,#252528);box-shadow:inset 0 0 0 .7px #ffffff26;color:#fff;font:500 12px/27px system-ui;text-align:center">${text}</i>`;
const BIN = '<svg viewBox="0 0 14 16" style="width:11px;height:12.500px;vertical-align:-1.500px;margin-right:6px;fill:none;stroke:#fff;stroke-width:1.300;stroke-linecap:round;stroke-linejoin:round"><path d="M1 3.500h12M5 3.300V1.500h4v1.800M2.400 3.700l.7 10.800h7.800l.7-10.800M5.200 6.500l.2 5.300M8.800 6.500l-.2 5.300"/></svg>', FOLDER = '<svg viewBox="0 0 16 13" style="width:14px;height:12px;vertical-align:-1.500px;margin:auto;position:absolute;inset:0;fill:none;stroke:#fff;stroke-width:1.300"><path d="M1 3a1.600 1.600 0 0 1 1.600-1.600h3l1.500 1.700h6.300A1.600 1.600 0 0 1 15 4.700v5.700a1.600 1.600 0 0 1-1.600 1.600H2.600A1.600 1.600 0 0 1 1 10.400z"/></svg>';
const CORNER = '<i style="position:absolute;left:0;top:13px;width:150px;height:24px;background:#000"></i>';
const SAFE = [320, 581].flatMap((y) => [37.500, 291, 545, 799].flatMap((x, n) => [pill(x, y - 13.500, 118, BIN + (y < 400 && n === 3 ? "Empty Trash" : "Move to Trash")), pill(x + 128, y - 13.500, 40, FOLDER)])).join("");
// The editor's picked segments are holes as well; the long empty lines are the gaps between its panes.
const FILL = `const D = g.getImageData(0, 0, k.width, k.height), d = D.data, W = k.width, H = k.height, clear = (x, y) => d[(y * W + x) * 4 + 3] < 128, gap = new Uint8Array(W * H);
  for (let y = 0; y < H; y++) for (let x = 0; x < W;) { let e = x; while (e < W && clear(e, y)) e++; if (e - x > 420) gap.fill(1, y * W + x, y * W + e); x = e + 1; }
  for (let x = 0; x < W; x++) for (let y = 0; y < H;) { let e = y; while (e < H && clear(x, e)) e++; if (e - y > 420) for (let n = y; n < e; n++) gap[n * W + x] = 1; y = e + 1; }
  for (let n = 0; n < W * H; n++) { const a = d[n * 4 + 3] / 255, b = gap[n] ? 26 : 91; for (let c = 0; c < 3; c++) d[n * 4 + c] = d[n * 4 + c] * a + b * (1 - a); d[n * 4 + 3] = 255; }
  g.putImageData(D, 0, 0);`;
for (const [name, [scale, density, target]] of process.argv[4] ? Object.entries(PARTS) : []) {
  if (only && !only.includes(name)) continue;
  const page = name.startsWith("storage"), cut = page ? 14 : 0;
  const [W, H] = await c.run(`(async () => { document.body.innerHTML = ${JSON.stringify(`<div id="p" ${page ? 'style="background:#5b5b60"' : ""}><img src="${data(path.join(process.argv[4], name + ".png"))}">${page ? CORNER : ""}${name === "storage-safe" ? SAFE : ""}</div>`)}; await Promise.all([...document.images].map((i) => i.decode())); const i = document.querySelector("#p>img"); i.style.width = i.naturalWidth / ${scale} + "px"; return [i.naturalWidth / ${scale}, i.naturalHeight / ${scale}]; })()`);
  const w = W - 2 * cut, h = H - 2 * cut, shot = await c.send("Page.captureScreenshot", { format: "png", captureBeyondViewport: true, clip: { x: cut, y: cut, width: w, height: h, scale: 1 } });
  const webp = await c.run(`(async () => { const i = new Image(); i.src = "data:image/png;base64,${shot.data}"; await i.decode(); const k = document.createElement("canvas"); k.width = ${Math.round(w * density)}; k.height = ${Math.round(h * density)}; const g = k.getContext("2d"); g.imageSmoothingQuality = "high"; g.drawImage(i, 0, 0, k.width, k.height); ${name === "customize-button" ? FILL : ""} return k.toDataURL("image/webp", .9).split(",")[1]; })()`);
  const out = path.join(root, "website/media", target); fs.writeFileSync(out, Buffer.from(webp, "base64")); console.log(target, Math.round(w * density) + "×" + Math.round(h * density), Math.round(fs.statSync(out).size / 1024) + " KB");
}
c.close(); setTimeout(() => process.exit(0), 600);
