# CONTEXT.md

All the context on the app in one page. Where files live: [AGENTS.md](AGENTS.md). Why things are
as they are: [DECISIONS.md](DECISIONS.md). The details: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## What it does

**Mac-Notch** (NotchIsland in the code) turns the MacBook's notch into a Dynamic-Island-style surface made of Liquid Glass.
On a screen without a notch (a monitor, a MacBook Air M1) it comes out of a notch's shape at the top.

- **At rest** it is exactly the notch — nothing of it covers a menu-bar item. Without a notch, a faint
  line (can be turned off) shows where it comes out.
- **Compact / banners**: music playing, timers and stopwatches, screen recording, battery and charger
  events hug the notch. (Volume and brightness are macOS's own.)
- **Calendar**: a plain calendar over its whole page, month by month. No account is connected.
- **Coding agents** (on from the beginning, one switch for all: Claude Code, Codex, Antigravity, Vibe, T3 Code; the app adds hooks to their settings): when an
  agent works, is done, or waits for a permission; all of what it asks is shown, and Allow and Deny are the user's click and nothing else's. Other apps' and
  macOS's own questions waiting behind other windows, or in a notification, are told of and led to, never answered from the notch.
- **Voice to Text** (Home's last quarter): what is said, typed where the cursor is in the app in front; recognized on the Mac.
- **Hover to open**: rest the pointer on the notch and it grows into a panel of six fixed pages: Home (music and Voice to
  Text), Shelf, Timer, Stats (CPU, GPU, memory, battery, chip temperature, disk), Calendar and Keyboard & Trackpad.
- **Keyboard & Trackpad**: a switch turns the MacBook's own keyboard off at one click, another its trackpad after a question; other keyboards and mice go on working.
- **Shelf**: drop files on the notch to keep them there.
- **Window Anchor**: a window dragged to the notch is held under it.
- **Menu bar item**: Quit and Launch at Login. There is no Settings window: preferences are edited in code.
- **Nothing is sent anywhere**: no diagnostics, reports or update checks.

## Who it's for

- **MacBook owners with a notch** first of all, who want the notch to be useful and the Mac to feel
  like an iPhone's Dynamic Island. A notch is not required: it works on other screens too. It needs
  Apple silicon or Intel, macOS 26 or later (tried on macOS 27, Apple silicon only).
- People who care about **looks**: it must feel native — Apple's glass, concentric corners, system
  controls, nothing overflowing — and smooth: dropped frames are noticed at once.
- People on **battery**: it runs all day, so its energy use (Activity Monitor's Energy Impact) is
  watched as closely as its look.
- A project of its own, made from the open-source NotchIsland (licences: `Support/ThirdPartyLicenses`).

## How it works

- **Swift 6 + SwiftUI + AppKit**, one SwiftPM package: `NotchIsland` (executable) and `NotchIslandKit`
  (everything else); everything on the main actor unless marked `nonisolated`.
- **The window**: a borderless, non-activating `NSPanel` above the menu bar, on every Space and over
  full-screen apps. Its frame is a "stage" that grows before a transition and shrinks back after.
- **One-way data flow**: system services push into feature stores → `IslandController` resolves the
  presentation (`idle | compact | banner | expanded`) → `IslandModel` applies it → views read stores.
  The presentation carries only the *kind* of content, so a track change never re-stages the window.
- **Energy**: nothing polls while the island is closed; animations on the render server (Core Animation); readings only while
  their page is shown; deferred work on the efficiency cores.
- **System hooks**: MediaRemote (Now Playing), Apple's on-device speech recognition and language model, CoreAudio (music
  bars), IOKit/SMC (battery, temperature), Accessibility (typing, Window Anchor), ScreenCaptureKit (recording).
- **Build & ship**: `Scripts/build.sh` → `build/Mac-Notch.app`; `Scripts/make-dmg.sh` →
  `NotchIsland.dmg`, signed by the one pinned certificate; release notes in README.md and in-app.
- **Testing**: Swift Testing suites (`Scripts/test.sh`, seconds), `notchisland://demo/…` URLs to show any state, `Scripts/perf/` to
  measure energy and frame rate.
