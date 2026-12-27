// The first page. Without this file every word is there; with it the Mac stays while the words go by, and its island
// opens, changes and can be tried.
(() => {
  /* ── The shop ────────────────────────────────────────────── */
  // The address of the checkout. While it is empty the page says that it is not on sale yet.
  const SHOP = "";

  const $ = (s, r = document) => r.querySelector(s), $$ = (s, r = document) => [...r.querySelectorAll(s)];
  const still = matchMedia("(prefers-reduced-motion: reduce)"), phone = matchMedia("(max-width: 760px)"), low = matchMedia("(min-width: 761px) and (max-height: 480px)");
  document.documentElement.classList.add("js");

  /* ── The island ──────────────────────────────────────────── */
  // Each state as the app has it: width, height, bottom corners and shoulders in points. `phone`: the app's own narrow
  // panel, whose words can be read there. `near`: how close the camera comes, so that a small notice is seen as well.
  const panel = (h, narrow) => ({ w: 604, h, r: 28, s: 10, near: 1, phone: narrow && { w: 460, h: narrow } });
  const banner = { w: 380, h: 80, r: 24, s: 8, near: 1.5 };
  const NOTCH = { w: 185, h: 32, r: 10, s: 0, near: 1.25 };
  const SCENES = {
    home: { ...panel(184, 328), alt: "The open island with music, a calendar, the battery and switches", spots: [["shelf", 42, "Open the Shelf"], ["home", 14, "Open Home"], ["search", 516, "Open search"]] },
    shelf: { ...panel(184, 184), alt: "The Shelf in the island with four files kept on it", spots: [["home", 14, "Open Home"], ["search", 516, "Open search"]] },
    player: { ...panel(184, 184), alt: "The player in the island: cover, title, buttons and the words of the song" },
    search: { ...panel(278, 278), alt: "Search in the island: saf finds Safari" },
    battery: { ...panel(184, 328), alt: "The island with each app’s share of the battery and a chart of eight days" },
    fans: { ...panel(184, 328), alt: "The fan at 3,400 turns a minute and the chip at 71 degrees, with the last ten minutes of both" },
    "set-power": { ...panel(328, 328), alt: "Processor, fans, each app’s share of the battery and the day’s charge on one island" },
    "set-music": { ...panel(232, 328), alt: "The player with the whole song’s words beside it, the line being sung in white" },
    live: { ...panel(366, 366), alt: "The open island with four rows under the widgets: a call in 5 minutes, a recording, an AI with a question and one that is done" },
    agentsall: { ...panel(366, 366), alt: "Four AI agents in a row each: one asks, one is done, two are at work" },
    board: { ...panel(184, 184), live: true },
    agentwork: { w: 256, h: 32, r: 16, s: 6, near: 2, alt: "Claude Code at work beside the notch" },
    agentask: { src: "agentask-whole", w: 480, h: 189, r: 28, s: 8, near: 1.25, alt: "Claude Code asks to build the app and run its tests, with Deny and Allow", spots: [["allow", 391.6, "Allow", 138.3, 79.8, 39]] },
    agentedit: { w: 480, h: 238, r: 28, s: 8, near: 1.2, alt: "Claude Code asks to change a file: two lines go, two come, with Deny and Allow", spots: [["allow", 391.6, "Allow", 187.3, 79.8, 39]] },
    agentdone: { w: 420, h: 90, r: 24, s: 8, near: 1.45, alt: "Claude Code is done: the map shows rain for a week, and every test passes" },
    shelfpreview: { src: "shelfpreview-phone", w: 460, h: 468, r: 28, s: 10, near: 1, alt: "The balloon’s photo open under the Shelf, the balloon lifted out of it",
      extra: `<div class="trick"><i class="dim"></i><img src="media/files/balloon-subject.webp" alt="" draggable="false"><span class="told" style="left:3.500%;top:5%">Balloon copied, without its background</span></div>` },
    shelfticket: { src: "shelfticket-phone", w: 460, h: 468, r: 28, s: 10, near: 1, alt: "A photo of a train ticket open under the Shelf, its words marked and copied",
      extra: `<div class="trick"><div class="marks">${[[5, 14, 47.500, 18], [5, 42, 49, 17], [77, 35.500, 14, 12], [77, 58, 20, 13]].map(([l, t, w, h], n) => `<i style="left:${l}%;top:${t}%;width:${w}%;height:${h}%;--i:${n}"></i>`).join("")}</div><span class="told" style="left:3.500%;top:5%">Copied: Harbour Bay, 24 Dec, 17:45…</span></div>` },
    lockcard: { w: 400, h: 138, r: 30, s: 0, near: 1.18, locked: true, alt: "The player on the Lock Screen, hanging from the notch above the time" },
    music: { w: 256, h: 32, r: 16, s: 6, near: 2.1, bars: 221.5, alt: "The song’s cover and sound bars beside the notch" },
    lyrics: { w: 328, h: 62, r: 22, s: 8, near: 1.8, bars: 257.5, alt: "The line being sung, under the notch", extra: `<span class="sung"><i>Right above the words I haven’t wrote</i><i>Hold the evening steady while I row</i><i>Island lights, keep a little glow</i></span>` },
    meeting: { w: 420, h: 90, r: 24, s: 8, near: 1.45, alt: "Design Review on Zoom starts in 5 minutes, with a button to join" },
    airpods: { w: 256, h: 95, r: 24, s: 10, near: 1.75, alt: "AirPods Pro connected, 80 percent" },
    timerdone: { ...banner, alt: "Timer finished, with one more minute or Done" },
    anchor: { ...banner, near: 1.2, alt: "Let go to anchor under the notch" },
    drop: { ...banner, near: 1.2, alt: "Drop to keep on the Shelf" },
  };
  const mac = $("#mac"), isle = $("#isle"), body = $(".isle-body", isle), made = new Map();
  const box = (name) => (phone.matches && SCENES[name].phone) || SCENES[name];

  const scene = (name) => {
    const s = SCENES[name], b = box(name), key = b === s ? name : name + "-phone";
    if (made.has(key)) return made.get(key);
    let el;
    if (s.live) el = $(`[data-live=${name}]`);
    else {
      el = document.createElement("div"); el.className = s.locked ? "scene is-bare" : "scene";
      const img = new Image((b.w + 48) * 3, (b.h + 4) * 3);
      img.src = `media/stage/${s.src ?? key}.webp`; img.alt = s.alt; img.draggable = false; el.append(img);
      if (s.bars) el.insertAdjacentHTML("beforeend", `<span class="bars" style="--x:${s.bars}" aria-hidden="true"><i></i><i></i><i></i><i></i><i></i></span>`);
      if (s.extra) el.insertAdjacentHTML("beforeend", s.extra);
      for (const [to, x, label, y, w, h] of b === s ? s.spots ?? [] : []) {
        const spot = document.createElement("button");
        spot.type = "button"; spot.className = "spot"; spot.dataset.to = to; spot.setAttribute("aria-label", label); spot.style.setProperty("--x", x);
        if (y) { spot.classList.add("go"); [["--y", y], ["--sw2", w], ["--sh2", h]].forEach(([k, v]) => spot.style.setProperty(k, v)); }
        el.append(spot);
      }
      body.append(el);
    }
    el.inert = true; el.style.setProperty("--sw", b.w); el.style.setProperty("--sh", b.h);
    made.set(key, el);
    return el;
  };

  let shown, zoom = 1, rest = innerHeight * .6;
  // null: the notch as it is. `near`: the camera's place, if not the state's own.
  const show = (name, near) => {
    shown = name;
    const s = name ? SCENES[name] : NOTCH, b = name ? box(name) : NOTCH, el = name && scene(name);
    for (const [k, v] of [["--w", b.w], ["--h", b.h], ["--r", s.r], ["--s", s.s]]) isle.style.setProperty(k, v);
    $$(".scene", body).forEach((o) => { o.classList.toggle("is-on", o === el); o.inert = o !== el; });
    // Never wider than the page, nor taller than the room above the words.
    const pt = mac.offsetWidth / 964;
    zoom = Math.min(near ?? s.near, (innerWidth * .94) / (b.w * pt), (rest - mac.offsetTop - innerHeight * .03) / ((b.h + 11) * pt)); mac.style.setProperty("--zoom", zoom.toFixed(3));
    mac.classList.toggle("is-locked", !!s.locked);
    $$("[data-show], [data-trick]").forEach((o) => o.setAttribute("aria-pressed", (o.dataset.show ?? o.dataset.trick) === name));
  };

  let turns = [];
  const stop = () => { turns.forEach(clearTimeout); turns = []; };
  const later = (ms, f) => turns.push(setTimeout(f, still.matches ? 0 : ms));
  // Someone who asked for less movement sees the last of them at once.
  const round = (names, pace) => { if (still.matches) return show(names.at(-1)); show(names[0]); names.slice(1).forEach((n, i) => later(pace * (i + 1), () => show(n))); };

  /* ── What each part of the tour does with it ─────────────── */
  const PARTS = {
    hero: { name: "Start", enter() { show(null, 1.45); later(1300, () => show("home")); } },
    live: { name: "Live activities", enter() { round(["meeting", "airpods", "live"], 1900); } },
    agents: { name: "AI agents", enter() { round(["agentwork", "agentask"], 1500); } },
    lyrics: { name: "Lyrics", enter() { round(["music", "lyrics"], 1700); } },
    files: { name: "The Shelf", enter() { file.classList.add("is-on"); putFile(false); }, leave() { file.classList.remove("is-on"); } },
    calls: { name: "Calls", enter() { win.classList.add("is-on"); isle.classList.add("has-camera"); low.matches ? hold() : putWindow(false); }, leave() { win.classList.remove("is-on"); isle.classList.remove("has-camera"); } },
    power: { name: "Battery and fans", enter() { round(["battery", "fans"], 3000); } },
    widgets: { name: "Widgets", enter() { show("board"); tour(); }, leave() { endTour(); } },
  };
  /** The app in front, as the menu bar has it */
  const FRONT = { agents: "Editor", lyrics: "Letters", calls: "Meeting" };
  const chapters = $$(".chapter"), words = chapters.map((c) => $(".words", c)), walls = $("#walls"), stage = $("#stage");
  const wall = (name) => {
    let img = $(`[data-wall=${name}]`, walls);
    if (!img) { img = new Image(); img.src = `media/desktops/${name}.webp`; img.alt = ""; img.dataset.wall = name; img.draggable = false; walls.append(img); img.offsetWidth; }
    return img;
  };
  $("#dots").innerHTML = chapters.map((c) => `<a href="#${c.id === "hero" ? "top" : c.id}" aria-label="${PARTS[c.dataset.chapter].name}"></a>`).join("");
  const dots = $$("#dots a");
  let part;
  const go = (i) => {
    const c = chapters[i], name = c.dataset.chapter;
    if (name === part) return;
    stop(); PARTS[part]?.leave?.(); part = name;
    const w = wall(c.dataset.wall); $$("img", walls).forEach((o) => o.classList.toggle("is-on", o === w));
    stage.style.setProperty("--glow", c.dataset.glow);
    $$("[data-desk]", mac).forEach((o) => o.classList.toggle("is-on", o.dataset.desk === name)); $("#app-name").textContent = FRONT[name] ?? "Finder";
    dots.forEach((d, n) => (n === i ? d.setAttribute("aria-current", "true") : d.removeAttribute("aria-current")));
    PARTS[name].enter();
    if (chapters[i + 1]) wall(chapters[i + 1].dataset.wall);
  };
  // The words fade as they come and go; the one nearest its place says what the island does.
  const measure = () => { rest = parseFloat(getComputedStyle(words[0]).top); };
  const follow = () => {
    if (stage.getBoundingClientRect().bottom < 0) return;
    const h = innerHeight; let now = 0;
    words.forEach((w, i) => {
      const d = (w.getBoundingClientRect().top - rest) / h, o = d > 0 ? 1 - (d - .03) / .2 : 1 + (d + .03) / .15;
      w.style.opacity = Math.max(0, Math.min(1, o)); w.style.visibility = o <= 0 ? "hidden" : "visible";
      if (d < .2) now = i;
    });
    go(now);
  };
  let due; const onScroll = () => { due ??= requestAnimationFrame(() => { due = undefined; follow(); }); };
  addEventListener("scroll", onScroll, { passive: true });
  addEventListener("resize", () => { measure(); follow(); if (shown !== undefined) show(shown); });

  // The buttons under the words
  document.addEventListener("click", (e) => { const b = e.target.closest(".chips [data-show]"); if (b) { stop(); show(b.dataset.show); b.scrollIntoView({ inline: "center", block: "nearest", behavior: "smooth" }); } });

  /* The start: it opens under the pointer and closes behind it, as on the Mac */
  const mouse = (e) => e.pointerType === "mouse";
  body.addEventListener("pointerenter", (e) => { if (part === "hero" && mouse(e)) { stop(); if (!shown) show("home"); } });
  body.addEventListener("pointerleave", (e) => { if (part === "hero" && mouse(e)) { stop(); later(450, () => show(null, 1)); } });
  body.addEventListener("click", (e) => {
    const spot = e.target.closest("[data-to]");
    if (spot?.dataset.to === "allow") { stop(); show("agentwork"); later(1300, () => show("agentdone")); }
    else if (spot) { stop(); show(spot.dataset.to); } else if (part === "hero" && !shown) { stop(); show("home"); }
  });

  /* ── Something to drag to the notch ──────────────────────── */
  // `near(x, y)`: it is close enough; `away`: what the island shows on the way there and what happens as it is let go.
  const point = () => mac.offsetWidth / 964;
  const draggable = (el, { near, sign, drop, back }) => {
    el.place = (x, y) => { el.at = [x, y]; el.style.setProperty("--x", x * point() + "px"); el.style.setProperty("--y", y * point() + "px"); };
    el.addEventListener("pointerdown", (e) => {
      if (e.button) return;
      e.preventDefault(); stop(); el.setPointerCapture(e.pointerId); el.classList.add("is-dragging");
      const from = [...el.at], x = e.clientX, y = e.clientY, per = point() * zoom; let on = false;
      const move = (m) => {
        el.place(Math.max(-440, Math.min(440, from[0] + (m.clientX - x) / per)), Math.max(32, from[1] + (m.clientY - y) / per));
        if (near(...el.at) !== on) { on = !on; show(on ? sign : null, 1.2); }
      };
      const end = () => { el.classList.remove("is-dragging"); el.removeEventListener("pointermove", move); on ? drop() : back(); };
      el.addEventListener("pointermove", move);
      el.addEventListener("pointerup", end, { once: true }); el.addEventListener("pointercancel", end, { once: true });
    });
  };
  addEventListener("resize", () => [file, win].forEach((o) => o.at && o.place(...o.at)));

  // As far to the side as it can lie and still be seen whole, once the camera has come this close.
  const beside = (far, half) => { const room = innerWidth / 2 / (point() * Math.min(1.2, (innerWidth * .94) / (185 * point()))) - half - 14; return room < 60 ? 0 : Math.min(far, room); };

  /* A file for the Shelf */
  const file = $("#file"), dropButton = $("#drop");
  const keepFile = (then = "shelf") => { file.place(0, 20); file.classList.add("is-in"); show(then); dropButton.textContent = "Take it out"; };
  function putFile(kept) { file.classList.remove("is-in"); file.place(beside(250, 56), phone.matches ? 170 : low.matches ? 56 : 120); show(kept ? "shelf" : null, 1.2); dropButton.textContent = "Drop it in"; }
  draggable(file, { near: (x, y) => y < 105 && Math.abs(x) < 190, sign: "drop", drop: () => keepFile(), back: () => show(null, 1.2) });
  dropButton.addEventListener("click", () => {
    stop();
    if (file.classList.contains("is-in")) return putFile(false);
    show("drop"); file.place(60, 62); later(950, () => keepFile());
  });
  $$("[data-trick]").forEach((b) => b.addEventListener("click", () => { stop(); keepFile(b.dataset.trick); b.scrollIntoView({ inline: "center", block: "nearest", behavior: "smooth" }); }));

  /* A window to hang under the notch */
  const win = $("#win"), hang = $("#hang");
  const hold = () => { show(null, 1.2); win.place(0, 32); win.held = true; hang.textContent = "Take it down"; };
  function putWindow(held) { win.held = held; show(null, 1.2); const x = beside(215, 165); win.place(x, x ? 72 : 104); hang.textContent = "Hang it up"; }
  draggable(win, { near: (x, y) => y < 100 && Math.abs(x) < 150, sign: "anchor", drop: hold, back: () => { win.held = false; hang.textContent = "Hang it up"; show(null, 1.2); } });
  hang.addEventListener("click", () => { stop(); if (win.held) return putWindow(false); show("anchor"); win.place(0, 88); later(850, hold); });

  /* ── A widget to resize ──────────────────────────────────── */
  const SIZES = {
    systemStats: ["2x1", "2x2", "3x1", "3x2", "4x1", "4x2", "4x3", "5x1", "5x2", "5x3", "6x1", "6x2", "6x3", "7x3", "12x1"],
    battery: ["1x1", "2x1", "2x2", "3x1", "3x2", "4x1", "4x2", "4x3", "5x1", "5x2", "5x3", "6x1", "6x2", "6x3"],
    timer: ["3x1", "3x2", "4x1", "4x2", "4x3", "5x1", "5x2", "5x3", "6x1", "6x2", "6x3", "7x3", "12x1"],
    fanControl: ["2x1", "2x2", "3x1", "3x2", "4x1", "4x2", "4x3", "5x1", "5x2", "5x3", "6x1", "6x2", "6x3", "7x3", "12x1"],
    appUsage: ["3x2", "4x2", "4x3", "5x2", "5x3", "6x2", "6x3", "7x3"],
    monthCalendar: ["3x2", "4x2", "4x3", "5x2", "5x3", "6x2", "6x3"],
  };
  const TOURS = { fanControl: ["2x1", "3x2", "4x3", "7x3"], appUsage: ["3x2", "4x3", "7x3"], systemStats: ["2x1", "2x2", "4x2", "6x3"], battery: ["1x1", "2x2", "4x1", "6x3"], timer: ["3x1", "4x2", "7x3"], monthCalendar: ["3x2", "4x2", "6x3"] };
  const board = $(".board"), cells = $(".board-cells"), fit = $("#fit"), handle = $(".fit-handle"), kinds = $("#kinds"), told = $("#fit-size");
  let kind = "fanControl", size = "2x1", touring, asked = 0;
  const columns = () => (phone.matches ? 9 : 12), fitting = () => SIZES[kind].filter((s) => parseInt(s) <= columns());
  const layBoard = () => { board.style.setProperty("--c", columns()); cells.replaceChildren(...Array.from({ length: columns() * 3 }, () => document.createElement("i"))); };
  const resize = (next, forced) => {
    if (next === size && !forced) return;
    size = next;
    const [w, h] = size.split("x"), mine = ++asked, img = new Image();
    img.alt = `The ${$(`[data-kind=${kind}]`, kinds).textContent} widget at ${w} by ${h} cells`; img.draggable = false; img.src = `media/widgets/${kind}-${size}.webp`;
    const put = () => {
      if (mine !== asked) return;
      const old = $$("img", fit);
      fit.insertBefore(img, handle); setTimeout(() => old.forEach((o) => o.remove()), 230);
      fit.style.setProperty("--fw", w); fit.style.setProperty("--fh", h);
    };
    img.decode().then(put, put);
  };
  function endTour() { clearInterval(touring); touring = null; }
  function tour() {
    endTour();
    const list = TOURS[kind]; let i = 0;
    if (still.matches) return resize(list.at(-1), true);
    resize(list[0], true); list.forEach((s) => { new Image().src = `media/widgets/${kind}-${s}.webp`; });
    touring = setInterval(() => { if (++i >= list.length) return endTour(); resize(list[i]); }, 1100);
  }
  // The rows first, then the width among the sizes with as many.
  const nearest = (w, h) => {
    const pt = board.getBoundingClientRect().width / (columns() * 48 - 8), length = (n) => (n * 48 - 8) * pt, all = fitting().map((s) => s.split("x").map(Number));
    const rows = all.map((s) => s[1]).sort((a, b) => Math.abs(length(a) - h) - Math.abs(length(b) - h))[0];
    return all.filter((s) => s[1] === rows).sort((a, b) => Math.abs(length(a[0]) - w) - Math.abs(length(b[0]) - w))[0].join("x");
  };
  const say = () => { told.textContent = size.replace("x", " by ") + " cells"; };
  handle.addEventListener("pointerdown", (e) => {
    e.preventDefault(); endTour(); handle.setPointerCapture(e.pointerId); fit.classList.add("is-dragging");
    const at = board.getBoundingClientRect(), move = (m) => resize(nearest(m.clientX - at.left, m.clientY - at.top));
    const up = () => { fit.classList.remove("is-dragging"); handle.removeEventListener("pointermove", move); say(); };
    handle.addEventListener("pointermove", move);
    handle.addEventListener("pointerup", up, { once: true }); handle.addEventListener("pointercancel", up, { once: true });
  });
  handle.addEventListener("keydown", (e) => {
    const step = { ArrowRight: [1, 0], ArrowLeft: [-1, 0], ArrowDown: [0, 1], ArrowUp: [0, -1] }[e.key]; if (!step) return;
    e.preventDefault(); endTour();
    const [w, h] = size.split("x").map(Number);
    const next = fitting().map((s) => s.split("x").map(Number)).filter(([a, b]) => (step[0] ? b === h && (a - w) * step[0] > 0 : (b - h) * step[1] > 0))
      .sort((p, q) => Math.abs(p[0] - w) + 9 * Math.abs(p[1] - h) - Math.abs(q[0] - w) - 9 * Math.abs(q[1] - h))[0];
    if (next) { resize(next.join("x")); say(); }
  });
  kinds.addEventListener("click", (e) => {
    const b = e.target.closest("button"); if (!b) return;
    $$("button", kinds).forEach((o) => o.setAttribute("aria-pressed", o === b)); kind = b.dataset.kind; tour();
  });

  layBoard(); measure(); follow();
  phone.addEventListener("change", () => { layBoard(); measure(); part = undefined; follow(); });
  // The pictures of what comes next, once this one is there.
  addEventListener("load", () => setTimeout(() => Object.keys(SCENES).forEach(scene), 900));

  /* ── The looks, the islands, the disk ────────────────────── */
  // A picture changes once the next one is there, so that nothing blinks.
  const put = (img, src, alt, then) => { const next = new Image(); next.src = src; next.decode().catch(() => {}).then(() => { img.style.opacity = 0; setTimeout(() => { img.src = src; img.alt = alt; then?.(); img.style.opacity = ""; }, 180); }); };
  const press = (b) => $$("button", b.parentElement).forEach((o) => o.setAttribute("aria-pressed", o === b));
  const looks = $("#looks"), look = { look: "smoked", size: "standard", dark: false };
  const NAMES = { smoked: "clear glass", fade: "black that fades out", black: "solid black", extraSmall: "small", standard: "medium", large: "large" };
  looks.addEventListener("click", (e) => {
    const b = e.target.closest("button"); if (!b) return;
    if (b.dataset.look) { look.look = b.dataset.look; press(b); } else if (b.dataset.size) { look.size = b.dataset.size; press(b); } else { look.dark = !look.dark; b.setAttribute("aria-pressed", look.dark); b.textContent = look.dark ? "Light desktop" : "Dark desktop"; }
    put($("img", looks), `media/looks/${look.dark ? "system" : "systemLight"}-${look.look}-${look.size}.webp`, `The open island, ${NAMES[look.size]}, in ${NAMES[look.look]} over a ${look.dark ? "dark" : "light"} desktop`);
  });
  const ISLANDS = {
    music: [604, "rose", "An island for music: the player, the words of the song, volume and the speaker"], day: [604, "dawn", "An island for the day: what comes next with a button to join, the month, a clock, a timer and the time in Cupertino"],
    power: [604, "leaf", "An island for the Mac: processor, fans, each app’s share of the battery and the day’s charge"], wide: [856, "sky", "A wide island with six widgets: player, processor, calendar, files, copied things and battery"],
  };
  $("#setups").addEventListener("click", (e) => {
    const b = e.target.closest("[data-set]"); if (!b) return;
    const [w, on, alt] = ISLANDS[b.dataset.set], shot = $("#setups .shot"), img = $("img", shot); press(b);
    put(img, `media/stage/set-${b.dataset.set}.webp`, alt, () => { img.style.setProperty("--w", w); shot.style.backgroundImage = `url(media/desktops/${on}.webp)`; });
  });
  const DISK = { storage: $(".slab img").alt, "storage-safe": "What is safe to delete, a card each: Xcode’s build files 23.7 GB, app caches 18.4 GB, the Trash 9.1 GB and more, with what happens if you delete it and a button for it" };
  $("#storage").addEventListener("click", (e) => { const b = e.target.closest("[data-storage]"); if (b) { press(b); put($(".slab img"), `media/${b.dataset.storage}.webp`, DISK[b.dataset.storage]); } });

  /* ── Next to the others: on a phone one of them at a time ── */
  const which = $("#with"), pick = () => $$(".versus tr").forEach((r) => [...r.cells].forEach((c, i) => c.classList.toggle("is-picked", i === which.selectedIndex + 2 || c.colSpan > 1)));
  which.addEventListener("change", pick); pick();

  /* ── The film ────────────────────────────────────────────── */
  const film = $("#film"), video = $("video", film);
  $("#watch").addEventListener("click", () => {
    if (!video.src) { const name = phone.matches ? "film-tall" : "film"; video.src = `media/${name}.mp4`; video.poster = `media/${name}.jpg`; }
    film.showModal(); video.currentTime = 0; video.play().catch(() => {});
  });
  film.addEventListener("close", () => video.pause());
  film.addEventListener("click", (e) => { if (e.target === film || e.target.closest("button")) film.close(); });

  /* ── Getting it ──────────────────────────────────────────── */
  const buy = $("[data-buy]"), notYet = $("#not-yet");
  if (SHOP) { buy.href = SHOP; notYet.hidden = true; }
  else buy.addEventListener("click", (e) => { e.preventDefault(); notYet.animate?.([{ color: "#fff" }, { color: "" }], 1600); });
  // It is for the Mac: a phone can hand the page over.
  const send = $("#send");
  if (matchMedia("(hover: none) and (pointer: coarse)").matches && navigator.canShare?.({ url: location.href })) {
    send.hidden = false;
    send.addEventListener("click", () => navigator.share({ title: "NotchIsland", url: location.origin + location.pathname }).catch(() => {}));
  }
})();
