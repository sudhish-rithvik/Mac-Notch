// Photographs film.html frame by frame, in several Chromes at once, and has encode.swift make the film of it.
//   node Scripts/site-film/render.mjs            both films and their first pictures, into website/media
//   node Scripts/site-film/render.mjs stills 1.5 6 …   single moments, to look at: <folder>/still-<seconds>.jpg
// OUT=<folder>: where the frames go (a temporary folder otherwise). ONLY=wide|tall. FPS=60.
import { spawn, execFileSync } from "node:child_process";
import { createServer } from "node:http";
import fs from "node:fs"; import os from "node:os"; import path from "node:path"; import { fileURLToPath } from "node:url";
const here = path.dirname(fileURLToPath(import.meta.url)), root = path.resolve(here, "../.."), media = path.join(root, "website/media");
const out = process.env.OUT ?? fs.mkdtempSync(path.join(os.tmpdir(), "site-film-")), FPS = +(process.env.FPS ?? 60), POSTER = 5;
const types = { ".html": "text/html", ".css": "text/css", ".js": "text/javascript", ".png": "image/png", ".webp": "image/webp", ".jpg": "image/jpeg", ".woff2": "font/woff2" };
const server = createServer((q, r) => {
  const f = path.join(root, decodeURIComponent(new URL(q.url, "http://x").pathname));
  // The film and the site only: nothing else of this folder is served.
  if (![here, path.join(root, "website")].some((d) => f.startsWith(d + path.sep)) || !fs.existsSync(f)) return r.writeHead(404).end();
  r.writeHead(200, { "content-type": types[path.extname(f)] ?? "application/octet-stream" }); fs.createReadStream(f).pipe(r);
}).listen(0, "127.0.0.1");
await new Promise((r) => server.once("listening", r));
const address = `http://127.0.0.1:${server.address().port}/Scripts/site-film/film.html`, wait = (ms) => new Promise((r) => setTimeout(r, ms));

async function chrome(n, tall) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "site-film-chrome-")), port = 9810 + n;
  const p = spawn("/Applications/Google Chrome.app/Contents/MacOS/Google Chrome", ["--headless=new", `--remote-debugging-port=${port}`, `--user-data-dir=${dir}`, "--no-first-run", "--hide-scrollbars", "--force-color-profile=srgb", "about:blank"], { stdio: "ignore" });
  let page; for (let i = 0; i < 100 && !page; i++) { try { page = await (await fetch(`http://127.0.0.1:${port}/json/new?about:blank`, { method: "PUT" })).json(); } catch { await wait(150); } }
  const ws = new WebSocket(page.webSocketDebuggerUrl); await new Promise((r) => (ws.onopen = r));
  let id = 0; const waiting = new Map();
  ws.onmessage = (m) => { const d = JSON.parse(m.data); if (d.id) { waiting.get(d.id)(d); waiting.delete(d.id); } };
  const send = (method, params = {}) => new Promise((r, no) => { waiting.set(++id, (d) => (d.error ? no(new Error(method + " " + d.error.message)) : r(d.result))); ws.send(JSON.stringify({ id, method, params })); });
  const run = async (expression) => { const r = await send("Runtime.evaluate", { expression, awaitPromise: true, returnByValue: true }); if (r.exceptionDetails) throw new Error(r.exceptionDetails.exception?.description); return r.result.value; };
  await send("Emulation.setDeviceMetricsOverride", { width: tall ? 1080 : 1920, height: tall ? 1920 : 1080, deviceScaleFactor: 1, mobile: false });
  await send("Page.navigate", { url: address + (tall ? "?tall" : "") });
  for (let i = 0; i < 100; i++) { if (await run("typeof draw").catch(() => "") === "function") break; await wait(100); }
  await run("window.ready");
  const shoot = async (t, file) => { await run(`draw(${t})`); const r = await send("Page.captureScreenshot", { format: "jpeg", quality: 96 }); fs.writeFileSync(file, Buffer.from(r.data, "base64")); };
  return { run, shoot, close: () => { ws.close(); p.kill(); setTimeout(() => fs.rmSync(dir, { recursive: true, force: true }), 400); } };
}

const films = ["wide", "tall"].filter((f) => (process.env.ONLY ?? f) === f);
fs.mkdirSync(out, { recursive: true });
if (process.argv[2] === "stills") {
  await Promise.all(films.map(async (f, i) => { const c = await chrome(i, f === "tall"); for (const t of process.argv.slice(3)) await c.shoot(+t, path.join(out, `${f}-${t}.jpg`)); c.close(); }));
} else {
  const each = Math.max(1, Math.floor(Math.min(8, os.cpus().length - 2) / films.length));
  await Promise.all(films.map(async (f, k) => {
    const dir = path.join(out, f); fs.rmSync(dir, { recursive: true, force: true }); fs.mkdirSync(dir);
    const all = await Promise.all(Array.from({ length: each }, (_, i) => chrome(k * each + i, f === "tall"))), frames = Math.round((await all[0].run("DURATION")) * FPS); let next = 0;
    await Promise.all(all.map(async (c) => { for (let n; (n = next++) < frames; ) await c.shoot(n / FPS, path.join(dir, String(n).padStart(5, "0") + ".jpg")); }));
    const name = f === "tall" ? "film-tall" : "film";
    await all[0].shoot(POSTER, path.join(media, name + ".jpg")); all.forEach((c) => c.close());
    execFileSync("/usr/bin/swift", [path.join(here, "encode.swift"), dir, path.join(out, name + ".mp4"), String(FPS)], { stdio: ["ignore", "inherit", "ignore"] });
    fs.copyFileSync(path.join(out, name + ".mp4"), path.join(media, name + ".mp4"));
  }));
}
console.log(out); server.close(); setTimeout(() => process.exit(0), 600);
