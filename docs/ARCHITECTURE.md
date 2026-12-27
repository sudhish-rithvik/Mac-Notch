# Architecture

## Targets

| Target | What |
|---|---|
| `NotchIsland` (executable) | one line: `NotchIslandApp.main()` |
| `NotchIslandKit` (library) | everything else |
| `NotchIslandKitTests` | Swift Testing suites for every pure piece |

Swift 6 language mode with `defaultIsolation(MainActor)`: everything is on the main
actor unless it says `nonisolated`. Pure value types and the logic worth testing
(resolver, layout, stage geometry, power announcer, adapter protocol parsing, timer state machine…) are `nonisolated` and
`Sendable`. C callbacks (event tap, CoreAudio, IOKit) run off the
main actor and hop back explicitly.

## Layers

```
App/            NotchIslandApp, MenuBarItem (the menu bar's icon), AppDelegate, AppModel (composition root),
                AppCommand (URL parser), DemoDirector, FeaturePlan (preference → feature diff)
Island/         the island's brain
  IslandPresentation   idle | compact(activity) | banner(kind) | expanded(page) — KIND only, never data
  IslandResolver       pure: inputs → presentation (priority: expanded > drag > banner > timer > stopwatch > music)
  IslandLayout         pure: sizes, radii per presentation (compact/banner hug the notch, expanded scales)
  IslandModel          presentation, page, pin, hover; apply() brackets willTransition/didTransition
  BannerCenter         the one transient banner, deadlines, hold, pre-empting vs non-pre-empting posts
  IslandController     policy: hover dwell, close grace, never-visited timeout, drag & drop, banner hold
  PointerRest          a pointer already lying where a notice comes up holds nothing until it moves
  Window/              IslandPanel (the stage), IslandHostingView (hit test, hover, drops),
                       IslandWindowController (staging, re-anchoring, suspension), StageGeometry,
                       NotchMetrics, PointerMonitor
DesignSystem/   IslandGlass (the material), IslandGlassButtonStyle, IslandShape, Metrics, Motion
Views/          IslandRootView + Compact/, Banner/, Expanded/, Widgets/, Agents/, Components/
Features/       Media/, Power/, Shelf/, Timers/, Voice/, Agents/, AirPods/, Anchor/, ScreenRecording/ … — each an
                @Observable store + services
                Widgets/ — the fixed pages (FixedIslandLayout), what a widget is, its layouts: WIDGET-SYSTEM.md
System/         Permissions, SystemActivity, Haptics, LaunchAtLogin, Log
Settings/       Preferences (UserDefaults, "ni2." keys). There is no Settings window
```

Data flows one way: services push into feature stores; `IslandController` observes
the stores it needs (re-arming `withObservationTracking`), resolves the next
presentation and calls `IslandModel.apply`; the views read the stores directly.
Because the presentation carries only the *kind* of content, a
track change never re-stages the window or restarts a spring.

## The window

The panel is a borderless, non-activating `NSPanel` one level above the menu bar,
over full-screen apps too, never key, transparent, no shadow. It lies in a
Space of the app's own (`OwnSpace.stage`, private calls, at the level of the user's Spaces), so
it stands still while the user goes from one Space to another; a window on all Spaces is carried
off with each and gone until the next has arrived. Where the calls are missing it is on all
Spaces. In that Space `isOnActiveSpace` is false: ask `isWhereTheUserIs`.

`FullscreenMonitor` believes the first read in another Space (`SpaceInFront`), and two that agree in
the same one. An app in full screen the user has come to less than 0.5 s ago is `passing`: the music
does not step aside for it yet.

Its frame is a **stage** owned by `IslandWindowController`:

* at rest and idle it is exactly the notch rectangle — nothing of ours covers a
  menu-bar item;
* before a transition it grows to cover both ends plus a margin for spring
  overshoot, `Motion.settleDuration` later it shrinks to the resting frame;
* `IslandPanel.stage(_:)` is the only way to move it: it sets the frame without
  displaying, lays SwiftUI out for the new size, then displays — so the new size
  is a non-animated update of its own, ahead of the animated state change.

Two rules came out of a live crash and are load-bearing:

1. The `NSHostingView` is **not** the panel's content view. As the content view of
   a non-resizable window it resized the window to its SwiftUI content on every
   animation frame (even with `sizingOptions = []`), which moved the window during
   AppKit's constraint passes until AppKit threw. A plain `NSView` is the content
   view (`IslandStageView`); the panel refuses any frame it did not stage. The hosting view does not
   follow the window either: it lies in the window's `StageContentView` on a canvas that stays as
   large as the open panel's stage, top centre on top centre, so a window that grows or shrinks
   round it has nothing laid out again. (1x screens: it fills the window.)
2. Pointer state is never reported synchronously from inside a frame or rect
   change; it is re-evaluated on the next main-actor turn, coalesced.

Hit testing is scoped to the island rect (the union of both ends while a
transition runs). At idle an almost-transparent fill (alpha > 0) under the notch
lets the window server deliver hover.

## Screens

`IslandScreenPicker` picks the island's screen from every screen (`ScreenLocator.candidates()`, each
named by vendor-model-serial, which outlives a reconnection) and the user's `IslandScreenChoice`:
automatic (the notch, else the menu bar's screen), the MacBook's, or a monitor (that one, else any).
`IslandWindowController` re-anchors when the screens change and when the choice does — after the island
has closed if it is open. `DisplayCenter` reads the
screens a moment after they settle and posts `BannerKind.displays` when a monitor appears (not for 15 s
after a wake). A screen without a notch gets a drawn one (`NotchMetrics.synthesizedWidth`), and at rest
only `RestLineView`, a faint line, over the invisible hover target. `DisplayProfile` also knows the
notch-less MacBook panels (13.3-inch Air/Pro M1–M2, MacBook Neo), so the open island keeps its size.

## Glass

One material, defined in `IslandGlass`, taken from the CAD app: smoked clear glass
(`.clear.tint(.black.opacity(0.5))`), `.interactive()` under controls, accent-tinted
for active controls, fully clear for the sliding selection thumb. The panel is
pinned to `darkAqua`. The glass exists only while something is visible and extends
above the window top (clipped) so its top edge never draws a rim against the bezel.

The island is drawn on a canvas the size of its window, which changes only when the
window is re-staged. A transition animates the drawn outline (`IslandSurface`, an
animatable modifier that is also the insertion/removal transition), never a frame, and
the content inside keeps its size and place, so a morph neither re-lays it out nor
re-renders it. The surface glass is the island's body as a system rounded rectangle
(`IslandGlassBody`): Liquid Glass draws that analytically, while any other path is
rasterised again for every size (~100 MB of window-server textures per open). The two
small concave shoulders beside it are filled with the glass's smoke, and the outline
clip around the container gives the exact silhouette.

## Energy

Every signal is pushed by the system; there are no repeating timers. One-shot
deadlines (banner expiry, hover dwell, timer completion) are cancellable tasks
owned by exactly one object each. The equaliser is four `CABasicAnimation`s on the
render server, and so is the Now Playing progress line (`PlayedLine`, one linear
animation at 2 fps); the running times tick once a second, only while on screen.
Island springs end once they are visually settled (`LeanSpring`), and state set as a
view appears inside an open never rides its spring (`withoutAnimation`).

Work nobody waits on within the frame (a close's teardown) runs with the main
thread at background quality of service, on the efficiency cores (`MainThrift`). That is safe only
on a Mac with room for it: with the cores or the memory taken, a lowered thread gets almost no
processor, and the island — on the same thread — stands still. So nothing is lowered while the Mac
is busy or short of memory (`SystemLoad`: the load average past 90 % of the cores, or macOS's memory
warning), and a thread of its own watches every lowered stretch (`ThriftWatch`): it reads the main
thread's CPU time every 30 ms and, when the thread is starved or blocked — or, for work nobody is at
the Mac for, when the pointer reaches the notch or a key the island answers is pressed — gives it an
override to user-interactive at once and keeps anything from being lowered for a while. The main
thread cannot do that for itself: whatever would raise it runs on the thread that is not running.

SwiftUI draws the island's content as one flat list of layers, an item each. Where a change is only
"these items fade, those glide in" — the panel's page switch, the content's swap between a pill, a
banner and the panel where it is a plain cross-fade — SwiftUI makes the change at once and the
items' own layers carry it on the render server, on the same curves (`LeafLayerMotion`: two empty
marker views bound a piece of content's stretch of the list; `PanelPageMotion`,
`ContentSwapMotion`). The items, their order and what takes a click stay SwiftUI's. Where the
layers cannot be found, SwiftUI animates as before.

The panel's last page is kept for two minutes after a close (`IslandContentStack.keptPage`), also at
rest: there the content stack stays in the tree, unseen (opacity 0, the rest's own hit target over
it), so an opening from an empty notch only shows the page (system page picker included) instead of
building it. The other pages opened since are kept with it; only pages the picker does not have
(What's New) go a second after the close.

A kept panel must not notice that it is hidden or shown: whatever changes in its environment goes
through all of its views, twice per opening. What pauses there reads an object instead of a value
(`PanelHiding`), and the surface's style is set on each content, not on what they share
(`ContentGlass`). A `.geometryGroup()` round the panel keeps part of what the glass's change of material (the AirPods card's)
sets off out of it; the system's page picker still measures itself again, whatever is put between. To find what still changes: `Self._logChanges()` in a body and the
log of the subsystem `com.apple.SwiftUI`.

Memory macOS counts twice is counted once (`AliasTrim`, at rest, off the main thread): SwiftUI's
graph table leaves its old places mapped as it grows, and a page touched through two mappings is
charged twice. Such a place, wholly covered by another mapping of the same memory, is mapped onto
itself (the same memory, no page touched through it yet); memory mapped once is never touched.

## Browser playback

Commands to the system's Now Playing are checked (`AdapterCommandCheck`): a browser suspends a
background tab that has been paused for a few minutes, and the page then answers no command (play,
toggle, seek, the keyboard's play key — measured with YouTube in Safari). An unanswered command to a
browser is sent again with the browser brought forward for a moment, then the focus goes back to the
app the user was in. Play/pause from the island is always the explicit command, never a toggle. A
next or previous the page did not register falls back to the end (the page's autoplay moves on) or
the start of the video.

## The first launch

`PermissionRound` asks macOS for what is on and needs a permission, on a Mac that never had the app (`ni2.diagnostics.firstLaunch` is not there
yet), one question at a time: the system's sound, Accessibility. The next one waits for the answer: the
permission itself, or nobody being at it any more (neither macOS's question nor System Settings in sight). The last two are given in System
Settings, which would take the user out of an app in full screen: they wait until it is left. macOS 27.3 was not seen to put a question up for either:
Input Monitoring's list then has the app, switched off, and is opened after two seconds. Accessibility is no switch any more: 27.3 keeps that list for
apps with Apple's entitlement and gives the rest "System & App Protection Override", to which the user adds the app by hand. That list is opened at
once with `OverrideGuide` beside it, the steps in System Settings' own words (`OverrideLabels`, read from its strings in the system's language); every
Open System Settings button for Accessibility does the same. Nothing may touch Input Monitoring before its turn: a listen-only event tap tried
without it (`NotchBandGuard`) counts as having asked. Off the list before it is
asked (`ni2.permissions.toAsk`), so none comes twice, and a round the app was quit in goes on at the next launch. What the features ask for by
themselves waits for its turn meanwhile. To try it: `Scripts/first-launch.sh`.

## Permission requests

`Features/Agents/`, `Sources/NotchIslandAgentHook/`. On from the beginning, with one switch for all agents (Settings ▸ AI Live Activities: Claude Code, Codex and
ChatGPT, Antigravity, Vibe, T3 Code) and one for other apps (Live Activities ▸ Questions From Apps). The switch says what is wanted; the app connects each by itself
(`AgentCenter.connect`) as it starts, as any app opens, as the Mac wakes and as Settings shows it, so an agent that comes to the Mac later is connected then.
`AgentSettings.hooked` keeps whose hooks are in: gone from the agent's file though they were in, its user took them out, and it is left alone (`takenOut`) until
Connect Again beside it, or the switch turned on anew; never in, they are put in. T3 Code on this Mac is asked for its one-time link by its own tool (`connectT3`: five
tries over about a minute, then not before T3 opens again); a link its user took back in T3 is left alone the same way (`t3TakenOut`), a lost or expired one is made
anew (`T3Connection.wasTakenBack`). Only the app itself does all this (`Hooks.isTheApp`), never a test or a copy under another name.
Codex runs new hooks only once its user trusted them there; the app does not write that trust, it reads it (`CodexTrust`: the fingerprints in Codex's `config.toml`), so the same hooks put in again ask for nothing. Off, there is no socket, no hook, no connection and no observer.

* **`ClaudeHooks`** puts the app's hooks into an agent's settings and takes them out, a pure function of the file's text:
  what is not the app's stays letter for letter, and what is not strict JSON is refused. **`ClaudeSettingsFile`** reads and
  writes it (`~/.claude/settings.json`, `~/.codex/hooks.json`, `~/.gemini/config/hooks.json`, `~/.vibe/hooks.toml`: `AgentMaker`), in one step, with a copy beside it
  (`….before-notchisland`) until it is off again. Our entries are known by the helper's name in their command, which does nothing once the app is gone.
* **`NotchIslandAgentHook`** is what the hooks start. It hands what the agent says to the app over the socket and, for a
  permission, prints the answer. Anything out of the way — no app, no word from it in two seconds, another user — and it prints
  nothing and ends with 0, which is the agent without a hook. Runs with nobody there are left alone: `claude -p`, and the SDK in a
  script (in an app, such as T3 Code, it is answered: the hook's answer withdraws the app's own question).
* **`AgentSocket`** listens in the user's own temporary folder (folder 0700, socket 0600, the other end's user checked).
  `AgentWire` is the message.
  Its place goes by the app's bundle ID, so a test or a copy of the app never takes the running app's; removed all the same, it is opened
  anew within a second (the folder is watched, nothing polls).
* **`AgentEvent`** reads the payload. `AgentRequest.parts` is everything of a call: fields it does not know are written out too,
  letters nobody sees by their number, and what is longer than a card holds cannot be allowed there.
* **`AgentText.gist`** is the piece of a message that is shown: its first line in words, never code, a table, a tag, a path or an ID;
  `AgentText.project` names a worktree by the project it is of. **`AgentRecords`** adds the session's name and its last words from the agent's
  own files (the end of the transcript, Codex's `session_index.jsonl`), on the socket's queue, every 5 s at most while it works.
* **`AntigravityHooks`**: Antigravity's own form. It waits for each hook and reads JSON from it (`{}`). Its hook before a tool is never used:
  its answer would allow the tool. That it waits for its user no hook says: **`AntigravityWatch`** looks at the conversation's record
  (`conversations/<id>.db`, a step at status 9) when it is written to.
* **`VibeHooks`**: Mistral Vibe's, tables of TOML at the end of its file (one written as a single list is refused). Vibe waits for a hook, shows whatever it
  prints and warns of one that fails, so `--vibe` prints nothing; it reads them as a chat is opened. No hook can answer a permission from outside, so a question is told
  of and led to. **`VibeWatch`** looks at the chat's folder (`~/.vibe/logs/session/unified/<id>`) for the two things no hook says: `listing-summary.json` is
  "idle" by a word younger than the turn (its user stopped it), and the journal is written to again after a question (it was answered). Neither is documented: without
  them the hooks alone still say when it works, asks and is done. To try it without an account: the app's own `vibe-app-server` with a `VIBE_HOME` of its own and a
  made-up model on localhost, over JSON lines (`initialize`, `session/start`, `turn/start`).
* **`T3Links`**, **`T3Connection`**, **`T3Protocol`**: this Mac's T3 Code server, over a WebSocket (Effect RPC,
  `orchestration.subscribeShell`, protocol 2). Let in by one of T3's one-time links, made by `t3 pair` on this Mac, for
  `orchestration:read` only. The token is bound to a key of the app's (DPoP), lasts an hour and is asked anew at each connection; both are in the Keychain
  (`T3Keychain`), the server's name and address in the settings. Redirects are not
  followed. Tried again after 3 s to 2 min, and at once as the Mac wakes or changes networks.
  `T3Shell.workers` says who is at work in a thread: its own agent, those it sent out (`T3Session.helpers`, threads of their own under the same root), or only
  those (`isLeftToThem`); `AgentMind.names` puts it in words.
* **`T3Others`**, **`T3AppWatch`**, **`T3AppFiles`**: the other machines this Mac's T3 is connected to, without a link. T3's app saves each one's
  list of threads here, half a second after a change and every 10 s at most (`~/Library/Application Support/t3code-v2/IndexedDB`: LevelDB; the value
  is Blink's and V8's wrapping, Snappy, JSON in the form `T3Shell` takes, or a file of its own when it is long). Only read, only while the app is open, with
  this Mac's T3 connected. The folder and the file written to are watched, there is no polling: the new end of
  the log is read; as T3 goes on in a new one, everything is once more, tables too (only their blocks that hold the lists). The machine's name is the only thing
  taken from its `server-config`. T3 does not write down that a machine went out of reach, so what is at work is dropped after 20 min without a word
  (3 h for one that only waits for what it left running: a long command says nothing); an unknown
  form, or T3 closed, and nothing is shown.
* **`AgentCenter`** holds the sessions (`AgentSession`: working, asks, done, failed), the questions and the notices. `click(_:on:)` is the only way to an answer: the
  question shown, by its button, 0.6 s after it came up at the earliest. No time-out, URL or key leads there.
* **`WaitingApps`** finds what other apps, and macOS, ask in a dialog behind other windows (`WaitingWindow`: by its shape, so in any
  language) or in a notification (`WaitingBanner`: by its words). Accessibility events only, no polling; standard windows are never
  looked into. It never presses a button in them: the card leads there (`AgentRequest.Kind.elsewhere`). Covered, a dialog is told
  of after 3 s, in plain sight after 20 s; in the app in front, never.

A session is yellow as long as anything of it waits (`AgentCenter.waits`: which agent, for which tool): a permission, and also a question or plan of
Claude Code's own, or a window of its app, which its `PreToolUse` hook tells of (`AgentEvent.Kind.waits`; matched to those tools alone, it answers nothing). A
tool of another agent, or one begun before it asked, ends nothing. With `asksHere` off a question gets no card, only the dot. As the app starts, chats at work
in Claude's app are read from its own files (`ClaudeChats.atWork`).

A session that is done stays until its user has been there: its app has come to the front since; in Claude's own app its chat has (`ClaudeChats`, the
app's file of it says when it was last come to); a thread of T3's when T3 says it was opened, on whichever machine (one that was open as it ended is marked as opened by T3 at once, `wasOpen`: it stays green until T3 comes to the front). Looked at as it
ended, it is green for 8 s. ✕ on its row does it too. What
this Mac's own T3 runs is told of by T3 while it is connected, not by the agents' hooks as well; a permission still gets its card.

Claude Code asks in the terminal at the same time, and the first answer counts. It does not tell a waiting hook that the
terminal was answered, so a question goes when the tool has run, the turn has ended or was interrupted, or the process is gone.

Codex (0.179, tried) is different: it asks by itself only once the hook has ended, so `holdsAsker` questions are held only while their
card is seen and then handed back (`handBack`): Codex asks, the notch leads there. With Codex in front the hook ends at once. It runs a new hook
only after its user has looked at it (`/hooks`; known by its place in the file, so ours go last), and the app does not write that
trust itself. When another model reviews what is asked (`approvals_reviewer` in the session's record), nothing is shown.

On the island: a question comes down once (`BannerKind.agentRequest`), then waits beside the notch (`CompactActivity.agents`,
above a call and timers, below a recording), its card under the pointer (`ExpandedPage.agent`). `AgentCenter.marks` is what stands beside the notch: an app's icon once (`AgentMark`), however many of its sessions there are, with the still dot of the one
that needs its user most (`State.rank`): yellow, red, green, gray. They keep their places as their dots change. Up to four, or only the neediest
(`showsSeveral`). One switched off on its tile in Settings (`AgentSettings.quiet`, `t3Quiet`) keeps its hooks and is not heard. What T3 Code runs is T3's (`AgentBrand.t3`), whichever model it is; the model (`AgentMind`) and the machine are only said in the panel's row
and the notice (`AgentSession.place`). Whatever else goes on — the music, a line of the song, a new title, a timer, a call — keeps its pill as it is, and the
agents stand outside it (`besideMusic`, `IslandLayout.agentsBeside`, `AgentsOutside`), a question too; never on the Lock Screen. Alone they have a pill of
their own (`AgentCompact`). The panel has a row for each session (`LiveItem.Kind.agent`). An agent whose app
is in front has no icon (`isInSight`; also one in full screen on the notch's screen while the keys go to another display), and has it back in its place as that app is
left. What plays being in full screen hides everything else of the island (`hidesForFullscreenVideo`), not the agents: their icons stay beside a page in Safari's
full-screen window or a music app, and go only for a video that fills the screen (`AppModel.isVideoFillingScreen`, by the toolbar's own window: `FullscreenMonitor.toolbarOwners`);
a question and "done" come over that one too, as notices. `demo/agent?state=…` shows made-up ones; what is pressed on them goes nowhere.

## Diagnostics

`notchisland://demo/state` logs the presentation, staged frame, island rect and the
island's measured position (offset from the notch centre). Transitions, stage
frames, banner changes, feature start/stop and permission changes log at
`.notice`, so `log show` finds them.

