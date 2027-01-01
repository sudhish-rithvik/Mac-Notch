# The widget system

The pages are fixed boards of widgets, set in code (`FixedIslandLayout`). There is no editor and nothing about them is stored.

```
FixedIslandLayout.board(for: page)         → WidgetBoard: each widget's kind, cells and parts
   │
   ├─ WidgetLayouts.layout(widget, room)   → WidgetLayout: a slot per part        (pure, no views)
   │        one file per kind: Features/Widgets/Layout/Kinds/…Layout.swift
   ▼
WidgetPlacement.parts(of:in:)              → [PlacedPart]: the slots with their frames and looks
   ▼
WidgetCanvas(widget:room:) { part in … }   → draws each part at its frame; the kind only says what it shows
            WidgetText · WidgetButton · its own drawing (a line, a ring, a dial)
```

## The types

| Type | What it is |
| --- | --- |
| `IslandWidget` | A kind, its cells on the board (`GridRect`, twelve columns by three rows) and the parts it shows (`ElementID`). |
| `WidgetRoom` | The widget's inside (`size`), the padding round it and the widget's corners. |
| `WidgetSlot` | A part's place and what it is: `.text(TextSlot)`, `.button(ButtonSlot)` or `.drawing`. |
| `TextSlot` | How a text is set: size, weight, design, alignment, lines, tone, the widest text it comes to read. |

`VoiceTile` (Home's last quarter), `CalendarTile` (the calendar's whole page), `KeyboardTile` and `TrackpadTile` (half of the Keyboard & Trackpad page each) are views of their pages, laid over the board's cells
by `HomePage`; they are no widget kinds.

## Rules of a layout

- **A function of the widget and its room alone**, never of what a value reads now: nothing moves as that changes.
- **A text is set at the largest size that fits its frame** (`TextFit`), up to its slot's; a figure is never cut.
- **Corners are concentric** with the panel's (`ConcentricGeometry`).
- A widget is laid out for the design's cells (40 pt, 8 pt apart) and drawn smaller as a whole on a smaller island (`ZoomedWidgetView`).

## Changing a page

Edit its board in `FixedIslandLayout`. `FixedIslandLayoutTests` checks that every cell is taken exactly once and that each page draws.

## A new kind

A case in `IslandWidgetKind`, its parts in `WidgetSpecs`, a layout in `Layout/Kinds`, a view in `Views/Widgets/Kinds`, and its line in
`IslandWidgetView`. Readings that cost something (chip sensors, CPU, battery details) start in `whileShown` and stop when unseen.
