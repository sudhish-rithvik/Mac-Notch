// The film as a function of time: draw(t) and nothing that runs by itself, so every frame comes out the same.
const tall = location.search.includes("tall"), W = tall ? 1080 : 1920, PT = tall ? 2.204 : 1.72, SITE = "../../website/";
document.documentElement.classList.add("js"); document.documentElement.classList.toggle("tall", tall);
const $ = (s, r = document) => r.querySelector(s), $$ = (s, r = document) => [...r.querySelectorAll(s)];
const clamp = (x, a = 0, b = 1) => Math.max(a, Math.min(b, x)), mix = (a, b, p) => a + (b - a) * p;

/* ── Motion ─────────────────────────────────────────────────── */
// The island's own curve, as in home.css: out quickly, a little past, and back.
const OPEN = [[0, 0], [.026, .028], [.054, .11], [.126, .42], [.186, .66], [.256, .86], [.324, .975], [.4, 1.028], [.46, 1.036], [.56, 1.022], [.68, 1.006], [.8, .999], [1, 1]];
const open = (p) => { if (p <= 0) return 0; if (p >= 1) return 1; const i = OPEN.findIndex(([x]) => x > p), [a, u] = OPEN[i - 1], [b, v] = OPEN[i]; return mix(u, v, (p - a) / (b - a)); };
const bezier = (x1, y1, x2, y2) => (x) => {
  if (x <= 0) return 0; if (x >= 1) return 1;
  let lo = 0, hi = 1, t = x; const c = (a, b, s) => 3 * a * s * (1 - s) ** 2 + 3 * b * s * s * (1 - s) + s ** 3;
  for (let i = 0; i < 24; i++) { c(x1, x2, t) < x ? (lo = t) : (hi = t); t = (lo + hi) / 2; }
  return c(y1, y2, t);
};
const ease = bezier(.32, .72, 0, 1), both = bezier(.6, 0, .2, 1), camera = bezier(.45, 0, .1, 1);

/* ── What is on, and when ───────────────────────────────────── */
// Each part: from when, its desktop, its light, its words with their first and last moment.
const PARTS = [
  { at: 0, wall: "dawn", glow: "#8a5442", say: [[["That black notch?", "That black\nnotch?"], .7, 2.75], [["Point at it.", "Point at it."], 3.15, 5.9]] },
  { at: 6.1, wall: "rose", glow: "#8f2546", say: [[["Your song, line by line.", "Your song,\nline by line."], 6.5, 10.35]] },
  { at: 10.5, wall: "slate", glow: "#3e5370", say: [[["Everything going on, in one place.", "Everything going\non, in one place."], 10.9, 14.95]] },
  { at: 15.1, wall: "sea", glow: "#17606a", say: [[["Put files aside for later.", "Put files aside\nfor later."], 15.5, 18.75]] },
  { at: 18.9, wall: "night", glow: "#43398f", say: [[["Your AI asks. You answer up here.", "Your AI asks.\nYou answer up here."], 19.3, 23.55]] },
  { at: 23.7, wall: "sand", glow: "#7d4c22", say: [[["Read your notes. Keep eye contact.", "Read your notes.\nKeep eye contact."], 24.1, 28.05]] },
  { at: 28.2, wall: "sky", glow: "#234fae", say: [[["Make it yours.", "Make it yours."], 28.6, 32.05]] },
  { at: 32.2, wall: "leaf", glow: "#2c6248", say: [[["See what drains your battery.", "See what drains\nyour battery."], 32.6, 35.2]] },
];
const END = 35.5, DURATION = 39;
// The island's states: width, height, bottom corners, shoulders, how close the camera comes.
const panel = (h, narrow, z = 1.06) => (tall && narrow ? { w: 460, h: narrow, r: 28, s: 10, z: 1 } : { w: 604, h, r: 28, s: 10, z: tall ? .77 : z });
const small = (w, h, r, s, z) => ({ w, h, r, s, z: tall ? Math.min(z, 452 / w) : z });
const SIZE = {
  none: small(185, 32, 10, 0, 1.45), far: small(185, 32, 10, 0, 1.18), home: panel(184, 328, 1.12), board: panel(184, 184, 1.12), player: panel(184, 184, 1.12), shelf: panel(184, 184, 1.12), battery: panel(184, 328, 1.12),
  live: panel(366, 366, .8), agentask: small(480, 189, 28, 8, 1.3), agentwork: small(256, 32, 16, 6, 2.2), agentdone: small(420, 90, 24, 8, 1.65), music: small(256, 32, 16, 6, 2.4), lyrics: small(328, 62, 22, 8, 2), meeting: small(420, 90, 24, 8, 1.65), airpods: small(256, 95, 24, 10, 2),
  volume: small(380, 80, 24, 8, 1.75), anchor: small(380, 80, 24, 8, 1.18), drop: small(380, 80, 24, 8, 1.18),
};
const ISLE = [[0, "none"], [3.75, "home"], [6.3, "music"], [7.55, "lyrics"], [8.95, "player"], [10.65, "volume"], [11.45, "airpods"], [12.25, "meeting"], [13.1, "live"], [15.0, "far"],
  [16.55, "drop"], [17.1, "shelf"], [19.0, "far"], [19.5, "agentask"], [21.35, "agentwork"], [22.1, "agentdone"], [23.75, "far"], [25.65, "anchor"], [26.2, "far"], [28.3, "board"], [32.3, "battery"], [END - .1, "far"]];
const SIZES = [[28.3, 1, 1], [29.35, 2, 2], [30.2, 4, 1], [31.05, 6, 3]];
const onPhone = new Set(["home", "player", "shelf", "live", "battery"]), SOURCE = { agentask: "agentask-whole" };
const BARS = { music: 221.5, lyrics: 257.5 };

/* ── The scenery ────────────────────────────────────────────── */
const film = $("#film"), isle = $("#isle"), mac = $("#mac"), body = $(".isle-body"), scenes = {}, file = $(".file"), win = $(".win");
PARTS.forEach((p) => {
  p.img = new Image(); p.img.src = `${SITE}media/desktops/${p.wall}.webp`; $(".walls").append(p.img);
  p.words = p.say.map(([text, from, to]) => {
    const el = document.createElement("div"); el.className = "say";
    el.innerHTML = text[tall ? 1 : 0].split("\n").map((l) => l.split(" ").map((w) => `<i>${w}</i>`).join(" ")).join("<br>");
    film.append(el); return { el, from, to, words: $$("i", el) };
  });
});
for (const n of Object.keys(SIZE)) {
  if (n === "none" || n === "far") continue;
  let el = $(`[data-scene=${n}]`);
  if (!el) {
    el = document.createElement("div"); el.className = "scene";
    el.innerHTML = `<img src="${SITE}media/stage/${SOURCE[n] ?? n}${tall && onPhone.has(n) ? "-phone" : ""}.webp">` + (BARS[n] ? `<span class="bars" style="--x:${BARS[n]}"><i></i><i></i><i></i><i></i><i></i></span>` : "");
    body.append(el);
  }
  el.style.setProperty("--sw", SIZE[n].w); el.style.setProperty("--sh", SIZE[n].h); scenes[n] = el;
}
const COLS = tall ? 9 : 12, fit = $(".fit");
$(".board").style.setProperty("--c", COLS);
$(".board-cells").replaceChildren(...Array.from({ length: COLS * 3 }, () => document.createElement("i")));
const sizes = SIZES.map(([, w, h]) => { const i = new Image(); i.src = `${SITE}media/widgets/battery-${w}x${h}.webp`; fit.prepend(i); return i; });

/* ── The pointer ────────────────────────────────────────────── */
// In points, from the middle of the screen's top edge.
const corner = (w, h) => [-SIZE.board.w / 2 + 18 + w * 48 - 8, 40 + h * 48 - 8], FILE = tall ? [120, 170] : [250, 130], WIN = tall ? [0, 130] : [190, 96];
const POINTER = [
  [0, 150, 260], [2.7, 150, 260], [3.7, 24, 16], [5.6, 60, 120], [6.0, 60, 230],
  [15.1, FILE[0] + 30, FILE[1] + 90], [15.75, FILE[0] + 8, FILE[1] + 30], [15.95, FILE[0] + 8, FILE[1] + 30], [16.85, 30, 84], [17.05, 30, 84], [18.2, 120, 240],
  [20.1, 150, 270], [20.95, 194, 160], [21.3, 194, 160], [22.1, 150, 260],
  [23.8, WIN[0] + 60, WIN[1] + 150], [24.7, WIN[0] + 40, WIN[1] + 14], [24.95, WIN[0] + 40, WIN[1] + 14], [25.95, 40, 100], [26.15, 40, 100], [27.4, 150, 250],
  [28.4, 60, 240], [29.1, ...corner(1, 1)], [29.3, ...corner(1, 1)], [29.75, ...corner(2, 2)], [30.1, ...corner(2, 2)], [30.6, ...corner(4, 1)], [30.95, ...corner(4, 1)], [31.5, ...corner(6, 3)], [31.8, ...corner(6, 3)], [32.4, 120, 240],
];
const SEEN = [[2.3, 5.8], [15.2, 17.6], [20.0, 21.8], [24.0, 26.8], [28.5, 32.1]], HELD = [[15.85, 17.1], [21.15, 21.4], [24.85, 26.2], [29.2, 31.65]];
const pointerAt = (t) => { const i = POINTER.findIndex(([x]) => x > t); if (i < 0) return POINTER.at(-1).slice(1); if (!i) return POINTER[0].slice(1); const [a, x, y] = POINTER[i - 1], [b, u, v] = POINTER[i], p = both((t - a) / (b - a)); return [mix(x, u, p), mix(y, v, p)]; };

/* ── One moment ─────────────────────────────────────────────── */
const at = (list, t) => { let i = 0; while (i + 1 < list.length && list[i + 1][0] <= t) i++; return i; };
const rgb = (h) => [1, 3, 5].map((i) => parseInt(h.slice(i, i + 2), 16));

function island(t) {
  // Every change starts from where the last one had come to, so a quick round does not jump.
  let v = { ...SIZE.none, z: SIZE.none.z * .93 };
  ISLE.forEach(([from, name], i) => {
    if (from > t) return;
    const end = i + 1 < ISLE.length && ISLE[i + 1][0] <= t ? ISLE[i + 1][0] : t, dt = end - from, to = SIZE[name], p = open(dt / .62), q = ease(dt / .4), c = camera(dt / (i ? 1.05 : 3.4)), start = v;
    v = { w: mix(start.w, to.w, p), h: mix(start.h, to.h, p), r: mix(start.r, to.r, q), s: mix(start.s, to.s, q), z: mix(start.z, to.z, c) };
  });
  for (const k of "whrs") isle.style.setProperty("--" + k, v[k].toFixed(3));
  const i = at(ISLE, t), now = ISLE[i][1], before = i ? ISLE[i - 1][1] : "none", dt = t - ISLE[i][0];
  // While a state stays, the camera keeps creeping in.
  mac.style.setProperty("--zoom", (v.z * (1 + .012 * Math.sin(t * .5))).toFixed(5));
  for (const [n, el] of Object.entries(scenes)) {
    let o = 0, scale = 1, blur = 0;
    if (n === now) { o = clamp((dt - .07) / .24); scale = mix(.86, 1, ease((dt - .04) / .5)); blur = (1 - ease((dt - .05) / .36)) * 5; }
    else if (n === before) { o = 1 - clamp(dt / .14); scale = mix(1, .94, clamp(dt / .14)); blur = clamp(dt / .14) * 4; }
    el.style.visibility = o > 0 ? "visible" : "hidden"; el.style.opacity = o; el.style.scale = scale; el.style.filter = blur > .05 ? `blur(${(blur * PT).toFixed(2)}px)` : "none";
  }
}

function draw(t) {
  // The desktops, one over the other
  const n = PARTS.findLastIndex((p) => p.at <= t), into = n ? both((t - PARTS[n].at) / 1.1) : 1;
  PARTS.forEach((p, i) => { p.img.style.opacity = i === n ? into : i === n - 1 ? 1 : 0; p.img.style.zIndex = i === n ? 1 : 0; });
  const a = rgb(PARTS[Math.max(0, n - 1)].glow), b = rgb(PARTS[n].glow);
  $("#stage").style.setProperty("--glow", `rgb(${a.map((x, i) => mix(x, b[i], into).toFixed(0)).join(" ")})`);
  PARTS.forEach((p) => p.words.forEach(({ el, from, to, words }) => {
    el.style.display = t < from || t > to + .4 ? "none" : "";
    words.forEach((w, i) => {
      const p = ease((t - from - i * .07) / .85), q = clamp((t - to) / .3);
      w.style.opacity = clamp((t - from - i * .07) / .45) * (1 - q); w.style.transform = `translateY(${((1 - p) * 34 - q * 14).toFixed(2)}px)`; w.style.filter = p < .995 ? `blur(${((1 - p) * 9).toFixed(2)}px)` : "none";
    });
  }));
  island(t);
  $$(".bars i").forEach((b, i) => { b.style.transform = `scaleY(${(.55 + .24 * Math.sin(t * (8.2 + (i % 5) * 1.3) + i * 1.9) + .16 * Math.sin(t * 13.7 + i * 2.7)).toFixed(3)})`; });

  const [px, py] = pointerAt(t), held = HELD.some(([u, v]) => t > u && t < v);
  // The file: held, brought up, let go into the notch
  let [x, y] = FILE, o = clamp((t - 15.3) / .35), s = 1;
  if (t > 15.85) { x = px - 8; y = py - 30; }
  if (t > 17.1) { const q = ease((t - 17.1) / .4); x = mix(22, 0, q); y = mix(54, 14, q); s = mix(1, .12, q); o = 1 - clamp((t - 17.12) / .22); }
  file.style.translate = `${(x * PT).toFixed(2)}px ${(y * PT).toFixed(2)}px`; file.style.scale = s; file.style.opacity = o; file.style.visibility = o > 0 ? "visible" : "hidden";
  // The window: held, brought up, let go under the notch
  [x, y] = WIN; o = clamp((t - 23.95) / .4) * (1 - clamp((t - 28.05) / .3)); s = mix(.94, 1, ease((t - 23.95) / .6));
  if (t > 24.85) { x = px - 40; y = py - 14; }
  if (t > 26.2) { x = 0; y = mix(86, 32, open((t - 26.2) / .6)); }
  win.style.translate = `${(x * PT).toFixed(2)}px ${(y * PT).toFixed(2)}px`; win.style.scale = s; win.style.opacity = o; win.style.visibility = o > 0 ? "visible" : "hidden";
  $(".camera").style.opacity = clamp((t - 24.1) / .3) * (1 - clamp((t - 28) / .2));

  // The widget
  const g = at(SIZES, t), was = Math.max(0, g - 1), dt = t - SIZES[g][0], grow = g ? open(dt / .5) : 1;
  fit.style.setProperty("--fw", mix(SIZES[was][1], SIZES[g][1], grow)); fit.style.setProperty("--fh", mix(SIZES[was][2], SIZES[g][2], grow));
  sizes.forEach((im, i) => { im.style.opacity = i === g ? (g ? clamp(dt / .18) : 1) : i === was ? 1 : 0; im.style.zIndex = i === g ? 1 : 0; });
  $(".fit-handle").style.zIndex = 2;

  // The pointer
  const seen = Math.max(0, ...SEEN.map(([u, v]) => clamp((t - u) / .3) * (1 - clamp((t - v) / .3)))), pt = $("#pointer");
  pt.style.transform = `translate(${((482 - 11 + px - 4.500) * PT).toFixed(2)}px, ${((py - 2) * PT).toFixed(2)}px) scale(${held ? .88 : 1})`; pt.style.opacity = seen;

  // From black, and into the name
  const begin = clamp(t / 1.1), gone = both((t - END) / .9), end = $("#end"), c = t - END - .7;
  $("#stage").style.opacity = begin * (1 - gone); $("#stage").style.transform = `scale(${mix(1, .93, gone).toFixed(4)})`;
  end.style.visibility = c > 0 ? "visible" : "hidden";
  [...end.children].forEach((el, i) => { const p = ease((c - i * .13) / .9); el.style.opacity = clamp((c - i * .13) / .5); el.style.transform = `translateY(${((1 - p) * 26).toFixed(2)}px)`; });
  film.style.opacity = 1 - clamp((t - DURATION + .35) / .33);
}
window.draw = draw; window.DURATION = DURATION;
window.ready = Promise.all([document.fonts.ready, ...[...document.images].map((i) => i.decode().catch((e) => console.error(i.src, e)))]).then(() => { draw(0); return true; });
if (location.search.includes("play")) window.ready.then(() => { const s = performance.now(), f = (n) => { draw(((n - s) / 1000) % DURATION); requestAnimationFrame(f); }; requestAnimationFrame(f); });
