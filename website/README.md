# The NotchIsland website

Three pages, no build step: open them, edit them, put the folder on any host.

```
website/
├── index.html      ← the first page: one Mac that stays while the words go by
├── details.html    ← the small print: comparison, energy, privacy, install, questions
├── features.html   ← every feature in pictures, the fine points folded under them
├── css/            ← base (all pages), home (the first page, also used by the film), pages (the two for reading)
├── js/             ← home (the Mac, the film, the shop), pages (the comparison on a phone, the feature search)
├── fonts/          ← Inter, for computers without San Francisco
└── media/
    ├── stage/      ← the island in each state; …-phone: the app's own narrow panel
    ├── widgets/    ← the six widgets that can be resized, at each size, and one size of others
    ├── looks/      ← the same player six ways, and photographs of the island in each look and size
    ├── files/      ← the made-up pictures on the Shelf (photos.mjs)
    ├── storage…, customize, anchor-scene ← the Storage pages with sample numbers, the editor, a held window
    ├── desktops/   ← the wallpapers, drawn for this page
    ├── cover.png   ← the made-up song's cover
    ├── film.mp4, film-tall.mp4 and their first pictures
    └── og.jpg      ← the picture shown when the link is shared (a frame of the film)
```

## How it is meant to feel

- Black, and one thing to look at. Colour is only on the Mac's screen; the page takes its light from it.
- One Mac for the whole tour. The island, the desktop and the camera change; the Mac does not go away.
- A title of a few words, one sentence, something to press. Words anyone knows.
- The price is said twice: small at the start, and at the end. Nowhere between, not in the menu.
- What other notch apps don't have comes first: live activities, AI agents, lyrics, the Shelf's tricks, a window
  under the camera, battery and fans, widgets of any size; then changing the look of everything, Storage, and the
  comparison. What every notch app has (volume, headphones, timer) is eight small pictures. Search and Siri are
  one of those eight, no more.

## The shop

`SHOP` at the top of `js/home.js` is the address of the checkout. While it is empty, the button at the end
says that the app is not on sale yet.

## Look at it

```bash
python3 -m http.server 4173 --directory website
```

Then open http://localhost:4173.

## Put it online

It is on GitHub Pages at https://vdavid0814.github.io/notch-island-public/, from the `gh-pages` branch of
`notch-island-public`, which holds only this folder (without this file). To update it, copy the folder's
files over that branch and push. All paths are relative, so any static host works; after a move, change
`canonical`, `og:url` and `og:image` in the pages. A page that sells needs
another host than GitHub Pages.

## The pictures are the app's own

The tests draw the app's real views without a screen, with made-up content, so nothing of anyone's Mac is in
them. `pictures.mjs` then makes the page's pictures, and puts in the two things the app does not draw without a
screen: its glass buttons, and the cover in the player.

```bash
NI_SCENES=/tmp/scenes NI_APPEARANCE=dark NI_GLASS_TINT=0 Scripts/test.sh --filter SiteScenes
```

```bash
node Scripts/site-film/pictures.mjs /tmp/scenes all /tmp/parts
```

```bash
NI_PARTS=/tmp/parts NI_APPEARANCE=dark NI_GLASS_TINT=0 Scripts/test.sh --filter SiteParts
```

```bash
NI_DEMO_FANS=1 NI_SITE=/tmp/widgets NI_APPEARANCE=dark NI_GLASS_TINT=0 Scripts/test.sh --filter SitePictures
```

`NI_SCENE=home,search` draws only those. `siri.webp` is older: the app's sample answer has another question now.
The look under "Clear glass or solid black" is a photograph of the running app (`Scripts/settings-pictures.sh`).

`cover.mjs` and `desktops.mjs` in `Scripts/site-film` draw the cover and the wallpapers.

## The film

39 seconds, silent, 60 frames a second, upright for phones. It uses the page's own style sheet and pictures, so
draw it again when those change (about three minutes):

```bash
node Scripts/site-film/render.mjs
```

`Scripts/site-film/film.js` says what happens when; `render.mjs stills 5 9 …` makes single moments to look at.

## Keep it true

When a release changes something, these are the places that go out of date first:

- the number of widgets (60) on the first page and in the list, and of updates (54, the first three months)
- **Compare**, on the first page and in the details: read from each app's own pages on 26 and 27 December 2026.
  NotchNook's price is a Christmas offer that ends on 31 December. A dash or "Not listed" means that the page doesn't
  say it, never that the app can't
- **Energy**: from `docs/ENERGY-LOG.md`, with the month, the version and the Mac they were measured on
- **Privacy** and the permissions table
- "isn't notarized by Apple yet" in the questions and under Install, once it is
- "Not on sale yet", once `SHOP` is set
