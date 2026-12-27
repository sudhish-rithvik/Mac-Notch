// node Scripts/site-film/cover.mjs: the made-up song's cover (cover.html) → website/media/cover.png, which SiteScenes puts into the player.
import { chrome, here, root, wait } from "./chrome.mjs";
import fs from "node:fs"; import path from "node:path";
const c = await chrome(0, 640, 640, 1); await c.open("file://" + path.join(here, "cover.html")); await wait(200);
const shot = await c.send("Page.captureScreenshot", { format: "png" });
fs.writeFileSync(path.join(root, "website/media/cover.png"), Buffer.from(shot.data, "base64"));
c.close(); setTimeout(() => process.exit(0), 600);
