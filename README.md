# PaneLink

(Repo and source folders still use the working name EvenBetterSnap.)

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
scripts/bundle.sh --install      # builds build/PaneLink.app and copies it to /Applications
open /Applications/PaneLink.app
```

On first launch macOS asks for **Accessibility** access (System Settings › Privacy & Security ›
Accessibility). That is how any window manager moves other apps' windows. Quit BetterSnapTool
first so the two don't fight over the same shortcuts.

> `scripts/bundle.sh` signs with your **Apple Development** certificate when you have one, so
> the Accessibility grant survives rebuilds. Without one it falls back to ad-hoc signing, and macOS
> then treats every rebuild as a new app: remove PaneLink from the Accessibility list and
> add it again after each build.

## Using it

| How | What |
|---|---|
| Drag a window to a screen edge / corner | Halves and quarters (portrait: top / bottom halves) |
| Drag a window to the **top centre** of a display | Layout island (first time) or the saved grid overlay (see below) |
| Drag the handle between snapped windows | Resizes both (or all four in a grid) at once |
| Resize a snapped window from its shared edge | Neighbour follows |

### Layout island and saved grid

Every display has its own hot spot and its own saved layout. The hot spot is the top centre of the
display you're dragging on: 360 pt wide, from the top edge down through the menu bar (and notch)
to 24 pt below it, so you reach it even when macOS stops the dragged window under the menu bar.

1. **First time on a display:** drag a window to the top centre. A floating island of layouts
   drops down with the default layouts (below). Hover a layout for **0.6 s**
   (its progress bar fills) to pick it. The choice is saved for that display.
2. **After that:** dragging a window near the top centre of that display (within about 720 pt
   across and 120 pt under the menu bar, wider than the island's own hot spot) immediately covers
   the screen with the saved layout's grid, numbered zones. This works the same for the 2nd, 3rd…
   window, so you can fill the remaining slots one by one. Slots that already hold a snapped window
   are dimmed and show the app's name; dropping on one replaces that window. The grid stays up for the rest of the drag;
   move into a zone (it highlights, with the usual snap preview) and let go to snap there.
   Edge/corner snapping is paused while the grid is up.
3. **Snap Assist:** after you drop a window into a slot of the grid, the remaining empty slots
   on that display each list the other windows open on your desktop (app icon, name and title;
   no window thumbnails, so no Screen Recording permission). Click one to snap it there; the assist
   carries on until every slot is filled. **Esc**, **Skip** or a click outside closes it. Hovering a
   window highlights its slot. Menu bar › **Snap Assist** turns it off.
4. **Change it:** a small **Clear layout** island sits at the top centre while the grid is shown.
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

After these come your own layouts from the Layout Editor. Thumbnails shrink if the island would
be wider than 90% of the display.

### Layout Editor (custom layouts)

Menu bar › **Layout Editor…** opens a window where you draw your own layouts:

- **Left:** your custom layouts. **+** new, duplicate, **−** delete. Rename in the name field.
- **Canvas:** a screen-shaped area. Pick its shape under **Preview shape**: Landscape 16:10,
  Portrait 10:16, or any connected display (real aspect ratio).
- **Drag on empty space** to draw a zone. Edges snap to the **Grid** (1/4, 1/6, 1/8, 1/12 default,
  1/24), so zones drawn next to each other share exact edges and resize together after snapping.
- **Click** a zone to select it, **drag** it to move, drag its **corner/edge handles** to resize,
  **Delete** (or Delete Zone) removes it. Zones are numbered in the order they appear in the grid overlay.
- Overlapping zones are allowed but get a dashed orange outline and a warning.
- **Show on:** All screens, Landscape only or Portrait only. The island only offers the layout on
  matching displays.

Changes save as you go (JSON in UserDefaults) and show up in the island on the next drag. Custom
layouts work with the saved-per-display grid overlay and its Clear island. Deleting a custom layout
that a display had saved sends that display back to the island.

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

Menu bar options: drag snapping, layout picker (gates the island/grid flow), saved layouts, Snap Assist, linked resize, divider handles, shortcuts,
gap between windows (0–16 pt), launch at login.

## Architecture

```
Sources/SnapCore          Pure Swift, no AppKit, unit tested
  Layouts.swift           UnitRect zones, layout catalog per orientation
  SnapAction.swift        Keyboard actions → zones (orientation-aware)
  DragSnapResolver.swift  Cursor at edge/corner → zone
  HoverDwell.swift        Hover-to-activate timing, zone hit-testing, saved-layout lookup
  CustomLayouts.swift     Custom layout model (Codable), screen filter, editor grid snapping
  LinkedResize.swift      Co-resize maths: propagate edge moves, find/move dividers, nudge
Sources/EvenBetterSnap    The app
  AXWindow.swift          Accessibility wrapper (get/set frames of other apps' windows)
  ScreenSpace.swift       Cocoa ↔ top-left screen coordinates, display helpers
  Snapper.swift           Runs actions, remembers pre-snap frames
  SnapGroupManager.swift  Snap groups per display + AXObserver resize/move notifications
  DividerHandles.swift    Floating grab handles on shared edges
  DragSnapController.swift, Overlays.swift  Drag-to-snap, preview, layout island, grid overlay
  SavedLayouts.swift      Per-display saved layout (UserDefaults, keyed by display UUID)
  CustomLayoutStore.swift Custom layouts as JSON in UserDefaults
  LayoutEditor.swift      Layout Editor window: SwiftUI list/controls + AppKit drawing canvas
  HotKeys.swift           Carbon global hotkeys
  AppDelegate.swift, HelpView.swift, Settings.swift  Menu bar UI and preferences
```

**How co-resize works.** When a window snaps, it joins the snap group for that display.
The app subscribes to that window's `AXMoved`/`AXResized` notifications. On a resize it compares
the new frame with the stored one, and for each edge that moved it finds windows whose opposite edge
touched the old edge (within a tolerance, since apps like Terminal size in character steps) and moves
that edge too. Frames we set ourselves are briefly suppressed so it never loops. A move with no size
change while the mouse button is down means the user is dragging the window away, so it leaves
the group; a move nobody dragged (the app or macOS moved it) keeps it in.

**Desktops (Spaces).** Groups are kept per display, and each member remembers its window-server id.
Only members on the desktop currently shown (`CGWindowListCopyWindowInfo`, on-screen only, public
API) take part in linked resize, divider handles, occupied slots and "replace the window in this
zone", so snapping on Desktop 2 never evicts or moves windows snapped on Desktop 1. Move/resize
notifications for a second after a Space switch are ignored, and a window only leaves its group
when it is really closed (`kAXErrorInvalidUIElement`), not when it is on another Space or minimised.

## Mac App Store build (Xcode)

`EvenBetterSnap.xcodeproj` is generated from `project.yml` with [XcodeGen](https://github.com/yonaskolb/XcodeGen)
(`brew install xcodegen`, then `xcodegen generate`). It builds **PaneLink.app** (bundle ID
`com.eklab.PaneLink`, team 49XG5J7387) with automatic signing, Hardened Runtime and App Sandbox,
the asset-catalog icon and `PrivacyInfo.xcprivacy`. `Package.swift` still works for
`swift build` / `swift test` and `scripts/bundle.sh` (a local, unsandboxed PaneLink.app).

- Name / bundle ID: `APP_DISPLAY_NAME`, `PRODUCT_NAME`, `PRODUCT_BUNDLE_IDENTIFIER` in `project.yml`.
- Version: `MARKETING_VERSION` / `CURRENT_PROJECT_VERSION` in `project.yml` (bump the build number for every upload).
- Entitlements (`Xcode/App/EvenBetterSnap.entitlements`): App Sandbox, plus two temporary
  `mach-lookup` exceptions, both needed and both to be explained in the App Review notes:
  - global-name `com.apple.universalaccessAuthWarn`, so the system "allow Accessibility" prompt can appear;
  - local-name `com.apple.axserver`, so the Accessibility API can reach other apps' windows. Without it the
    sandboxed app is trusted but every AX call to another app fails (kernel log:
    `deny(1) mach-lookup com.apple.axserver (per-pid)`), so nothing snaps and the island never appears.
- Archive and export without uploading:

```bash
xcodebuild -project EvenBetterSnap.xcodeproj -scheme EvenBetterSnap -configuration Release archive -archivePath build/PaneLink.xcarchive
xcodebuild -exportArchive -archivePath build/PaneLink.xcarchive -exportPath build/export -exportOptionsPlist Xcode/ExportOptions-AppStore.plist -allowProvisioningUpdates
```

Set `destination` to `upload` in `Xcode/ExportOptions-AppStore.plist` (or use Xcode › Product › Archive ›
Distribute App › App Store Connect › Upload) to send the build to App Store Connect.

The sandboxed app keeps its settings in its container, so it starts with fresh preferences and
needs its own Accessibility grant.

## App icon

`scripts/make_icon.py` draws the icon (indigo squircle, a blue window and three stacked rows
with the yellow divider handle). `scripts/build_icons.sh` regenerates everything from it:
`Resources/AppIcon-1024.png` (the design), a full-bleed square version, `AppIcon.iconset`,
`AppIcon.icns` (bundled by `scripts/bundle.sh`) and `AppIcon.appiconset` for an Xcode project.
The shipped icon is full-bleed because macOS 26 masks a full-bleed square to its own icon shape,
but shows an icon with its own rounded corners and margin on a grey tile.

## Troubleshooting

Drag logging (cursor, display under it, every display's frame and hot spot) is off by default:

```bash
defaults write com.eklab.PaneLink debugLogging -bool YES    # then relaunch
/usr/bin/log show --last 5m --predicate 'subsystem == "com.eklab.PaneLink"' --info
defaults delete com.eklab.PaneLink debugLogging
```

## Testing

```bash
swift test          # SnapCore: layouts, edge regions, linked resize, dividers, hover dwell, editor grid

# Debug builds can render the Layout Editor (sample data, nothing saved) to a PNG:
swift build && .build/debug/EvenBetterSnap --snapshot-layout-editor /tmp/editor.png   # or add: portrait | overlap
```

## Roadmap

- **v0.1 (this):** edge/corner snapping, portrait rows, layout island with saved per-display grid overlay, linked resize, divider handles, shortcuts, gaps.
- **v0.2:** custom shortcut recorder, "fill remaining space" in the Layout Editor.
- **v0.3:** "snap assist": after snapping one window, offer the other open windows to fill the remaining zones.
- **v0.4:** save/restore workspaces (window sets per display arrangement), Stage Manager / Spaces polish.
- **Distribution:** Developer ID signing + notarization, Sparkle updates, or App Store (requires sandbox
  exceptions that window managers usually can't get, so direct download is the realistic route).
