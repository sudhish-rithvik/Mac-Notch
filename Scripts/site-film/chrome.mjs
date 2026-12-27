// A Chrome without a window, spoken to directly: nothing to install.
import { spawn } from "node:child_process";
import fs from "node:fs"; import os from "node:os"; import path from "node:path"; import { fileURLToPath } from "node:url";
export const here = path.dirname(fileURLToPath(import.meta.url)), root = path.resolve(here, "../..");
export const wait = (ms) => new Promise((r) => setTimeout(r, ms));
export async function chrome(n, width, height, scale = 1) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "site-film-chrome-")), port = 9810 + n;
  const p = spawn("/Applications/Google Chrome.app/Contents/MacOS/Google Chrome", ["--headless=new", `--remote-debugging-port=${port}`, `--user-data-dir=${dir}`, "--no-first-run", "--hide-scrollbars", "--force-color-profile=srgb", "about:blank"], { stdio: "ignore" });
  let page; for (let i = 0; i < 100 && !page; i++) { try { page = await (await fetch(`http://127.0.0.1:${port}/json/new?about:blank`, { method: "PUT" })).json(); } catch { await wait(150); } }
  const ws = new WebSocket(page.webSocketDebuggerUrl); await new Promise((r) => (ws.onopen = r));
  let id = 0; const waiting = new Map();
  ws.onmessage = (m) => { const d = JSON.parse(m.data); if (d.id) { waiting.get(d.id)(d); waiting.delete(d.id); } };
  const send = (method, params = {}) => new Promise((r, no) => { waiting.set(++id, (d) => (d.error ? no(new Error(method + " " + d.error.message)) : r(d.result))); ws.send(JSON.stringify({ id, method, params })); });
  const run = async (expression) => { const r = await send("Runtime.evaluate", { expression, awaitPromise: true, returnByValue: true }); if (r.exceptionDetails) throw new Error(r.exceptionDetails.exception?.description); return r.result.value; };
  const open = async (url) => { await send("Page.navigate", { url }); for (let i = 0; i < 200; i++) { await wait(60); if (await run("document.readyState + location.href").catch(() => "") === "complete" + new URL(url).href) return; } throw new Error("did not open: " + url); };
  await send("Emulation.setDeviceMetricsOverride", { width, height, deviceScaleFactor: scale, mobile: false });
  return { send, run, open, close: () => { ws.close(); p.kill(); setTimeout(() => fs.rmSync(dir, { recursive: true, force: true }), 400); } };
}
