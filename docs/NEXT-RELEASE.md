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
- Voice to Text on Home: press the microphone, speak, and the words appear as they are said; Stop, then Copy or Clear. The speech is turned into text on the Mac itself, and nothing is kept.
