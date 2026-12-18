# EvenBetterSnap

A native macOS menu bar window manager that fixes two things BetterSnapTool doesn't do:

1. **Resize snapped windows together.** Windows snapped next to each other are linked like panes
   with a splitter. Drag the shared edge of either window and the other follows, or drag the
   handle that sits on the line between them. `⌃⌥=` / `⌃⌥-` grow or shrink the focused window
   and its neighbours fill the space. Drag a window away to unlink it.
2. **Portrait monitors.** The layout island offers 2, 3 and 4 **rows** on every display, and
   on a portrait display the thirds shortcuts become rows and the top and bottom screen edges
   snap to top/bottom halves instead of maximize.

macOS 13 Ventura or later, Apple silicon or Intel. Mac only.

## Install

```bash
scripts/bundle.sh --install      # builds build/EvenBetterSnap.app and copies it to /Applications
open /Applications/EvenBetterSnap.app
```

On first launch macOS asks for **Accessibility** access (System Settings › Privacy & Security ›
Accessibility). That is how any window manager moves other apps' windows. Quit BetterSnapTool
first so the two don't fight over the same shortcuts.

> The build is ad-hoc signed. After rebuilding, macOS may treat it as a new app: remove
> EvenBetterSnap from the Accessibility list and add it again. Signing with a real identity
> (`SIGN_IDENTITY="Apple Development: …" scripts/bundle.sh`) avoids that.

## Using it

| How | What |
|---|---|
| Drag a window to a screen edge / corner | Halves and quarters (portrait: top / bottom halves) |
| Drag a window to the **top centre** of a display | Layout island (first time) or the saved grid overlay (see below) |
| Drag the handle between snapped windows | Resizes both (or all four in a grid) at once |
| Resize a snapped window from its shared edge | Neighbour follows |

### Layout island and saved grid

1. **First time on a display:** drag a window to the top centre. A floating island of layouts
   drops down with the default layouts (below). Hover a layout for **0.5 s**
   (its progress bar fills) to pick it. The choice is saved for that display.
2. **After that:** dragging a window to the top centre of that display immediately covers the
   screen with the saved layout's grid, numbered zones. The grid stays up for the rest of the drag;
   move into a zone (it highlights, with the usual snap preview) and let go to snap there.
   Edge/corner snapping is paused while the grid is up.
3. **Change it:** a small **Clear layout** island sits at the top centre while the grid is shown.
   Hover it for **1 s** (its progress bar fills) to forget the layout; the layout island comes
   back in the same drag so you can pick again. Moving away early cancels.

Layouts are remembered per display (by display UUID), so a portrait monitor can keep 4 rows while
the laptop screen keeps halves. If a saved layout is no longer offered (e.g. saved by an older
version), you get the island again. Menu bar › **Saved Layouts** lists each display's
layout with **Clear** / **Clear All**.

The island offers the same seven layouts on every display, landscape or portrait, in this order:

| # | Layout | Zones |
|---|---|---|
| 1 | Quarters | 2 × 2 grid |
| 2 | Left \| Right | Two halves side by side |
| 3 | ¼ ½ ¼ | ¼ left, ½ centre, ¼ right |
| 4 | 3 columns | Three equal columns |
| 5 | Top / Bottom | Two halves, top and bottom |
| 6 | 3 rows | Three equal rows |
| 7 | 4 rows | Four equal rows |

Thumbnails shrink if the island would be wider than 90% of the display.

### Shortcuts

| Keys | Action |
|---|---|
| `⌃⌥ ← → ↑ ↓` | Left / right / top / bottom half |
| `⌃⌥ ↩` | Maximize |
| `⌃⌥ C` | Center |
| `⌃⌥ U I J K` | Top-left, top-right, bottom-left, bottom-right |
| `⌃⌥ D F G` | First / middle / last third (columns on landscape, **rows on portrait**) |
| `⌃⌥ E T` | First / last two thirds |
| `⌃⌥⇧ 1 2 3 4` | Row 1–4 of a 4-row stack |
| `⌃⌥ =` / `⌃⌥ -` | Grow / shrink focused window, snapped neighbours adjust |
| `⌃⌥ ⌫` | Restore size from before snapping |
| `⌃⌥⌘ →` | Move to next display |

Menu bar options: drag snapping, layout picker (gates the island/grid flow), saved layouts, linked resize, divider handles, shortcuts,
gap between windows (0–16 pt), launch at login.

## Architecture

```
Sources/SnapCore          Pure Swift, no AppKit, unit tested
  Layouts.swift           UnitRect zones, layout catalog per orientation
  SnapAction.swift        Keyboard actions → zones (orientation-aware)
  DragSnapResolver.swift  Cursor at edge/corner → zone
  HoverDwell.swift        Hover-to-activate timing, zone hit-testing, saved-layout lookup
  LinkedResize.swift      Co-resize maths: propagate edge moves, find/move dividers, nudge
Sources/EvenBetterSnap    The app
  AXWindow.swift          Accessibility wrapper (get/set frames of other apps' windows)
  ScreenSpace.swift       Cocoa ↔ top-left screen coordinates, display helpers
  Snapper.swift           Runs actions, remembers pre-snap frames
  SnapGroupManager.swift  Snap groups per display + AXObserver resize/move notifications
  DividerHandles.swift    Floating grab handles on shared edges
  DragSnapController.swift, Overlays.swift  Drag-to-snap, preview, layout island, grid overlay
  SavedLayouts.swift      Per-display saved layout (UserDefaults, keyed by display UUID)
  HotKeys.swift           Carbon global hotkeys
  AppDelegate.swift, HelpView.swift, Settings.swift  Menu bar UI and preferences
```

**How co-resize works.** When a window snaps, it joins the snap group for that display.
The app subscribes to that window's `AXMoved`/`AXResized` notifications. On a resize it compares
the new frame with the stored one, and for each edge that moved it finds windows whose opposite edge
touched the old edge (within a tolerance, since apps like Terminal size in character steps) and moves
that edge too. Frames we set ourselves are briefly suppressed so it never loops. A move with no size
change means the user is dragging the window away, so it leaves the group.

## Testing

```bash
swift test          # SnapCore: layouts, edge regions, linked resize, dividers, hover dwell
```

## Roadmap

- **v0.1 (this):** edge/corner snapping, portrait rows, layout island with saved per-display grid overlay, linked resize, divider handles, shortcuts, gaps.
- **v0.2:** custom shortcut recorder, custom layouts editor (e.g. 40/60 rows).
- **v0.3:** "snap assist": after snapping one window, offer the other open windows to fill the remaining zones.
- **v0.4:** save/restore workspaces (window sets per display arrangement), Stage Manager / Spaces polish.
- **Distribution:** Developer ID signing + notarization, Sparkle updates, or App Store (requires sandbox
  exceptions that window managers usually can't get, so direct download is the realistic route).
