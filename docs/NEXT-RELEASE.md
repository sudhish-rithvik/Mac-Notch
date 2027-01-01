# What the next release brings (draft)

What a user would notice of the work after 0.9.7 (63). Nothing here is released, and 0.9.7's own notes (`ReleaseNotes.current`,
the README, GitHub) stay as they went out. When the user asks for a release, the `whats-new` skill makes the page, the README
section and the GitHub notes from this list, against the app as it is then; the pictures are made then too. Add to it at every
commit; empty it once the release is out.

- macOS Spotlight keeps its global shortcut. Notch Siri, search and clipboard history are no longer available. Settings is removed from the island and menu, including startup preparation and caching.
- Window Anchor moves the real window under the notch without streaming a live copy. Screen recording remains available as its own feature.

- The status item is always available while the app runs, with Quit and a Launch at Login checkbox. Login registration is on by default and later user choices are respected.
- Fixed Home, Timer and Stats layouts replace the widget editor. Home has music on three quarters and Voice to Text on the last; Stats displays CPU, GPU, RAM, power, battery and storage readings.

- The app is called Mac-Notch.
- The calendar page is one calendar over the whole page: today, the month, and buttons to go through the months. No calendar account is connected, so there are no events, meeting notices or Join.
- Volume and brightness are shown by macOS itself again; the notch no longer shows them or takes their keys.
- Voice to Text on Home: press the microphone, speak, and each phrase is typed where the cursor is, in any app, with the fillers, repeats and slips of the tongue taken out and the grammar put right; Stop when done. The last dictation can be copied. It needs Accessibility. The speech is turned into text on the Mac itself, and nothing is kept.
- A smaller, lighter app: 13 MB on disk instead of 51, and a little less power and memory in use.
- Runs on macOS 26 and on Intel Macs too, not only on macOS 27 (not yet tried on either).
- A sixth page, Keyboard & Trackpad: one click turns the MacBook's own keyboard off, another switch its trackpad after asking. Other keyboards and mice keep working; the trackpad comes back when the mouse disconnects, the keyboard when the Mac locks or sleeps, and both when the app quits.
