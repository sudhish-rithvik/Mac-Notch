// node Scripts/site-film/desktops.mjs: draws the website's desktops (desktops.html) into website/media/desktops.
import { chrome, here, root } from "./chrome.mjs";
import fs from "node:fs"; import path from "node:path";
const to = path.join(root, "website/media/desktops"); fs.mkdirSync(to, { recursive: true });
const c = await chrome(0, 800, 600); await c.open("file://" + path.join(here, "desktops.html"));
for (const look of await c.run("Object.keys(LOOKS)")) {
  const data = await c.run(`(paint("${look}", 2400, 1300), webp(.95))`);
  fs.writeFileSync(path.join(to, look + ".webp"), Buffer.from(data, "base64")); console.log(look, (data.length * 0.75 / 1024) | 0, "KB");
}
c.close(); setTimeout(() => process.exit(0), 600);
