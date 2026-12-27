// node Scripts/site-film/photos.mjs: the made-up pictures the page's shelf holds, into website/media/files.
import { chrome, root } from "./chrome.mjs"; import fs from "node:fs"; import path from "node:path";
const to = path.join(root, "website/media/files"); fs.mkdirSync(to, { recursive: true });
const c = await chrome(0, 1200, 1700, 1); await c.open("file://" + path.join(root, "Scripts/site-film/photos.html"));
await c.send("Emulation.setDefaultBackgroundColorOverride", { color: { r: 0, g: 0, b: 0, a: 0 } });
const shot = async (y, format, name) => { const s = await c.send("Page.captureScreenshot", { format, quality: 88, captureBeyondViewport: true, clip: { x: 0, y, width: 1200, height: 800, scale: 1 } }); fs.writeFileSync(path.join(to, name), Buffer.from(s.data, "base64")); console.log(name, Math.round(s.data.length * .75 / 1024) + " KB"); };
await shot(0, "jpeg", "balloon.jpg"); await shot(800, "jpeg", "ticket.jpg");
await c.run(`document.querySelectorAll("#scene, #noise").forEach((e) => e.remove())`);
await shot(0, "webp", "balloon-subject.webp");
c.close(); setTimeout(() => process.exit(0), 400);
