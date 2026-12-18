import SnapCore
import SwiftUI

struct HelpView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 12) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .frame(width: 56, height: 56)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("EvenBetterSnap").font(.title2.bold())
                        Text("Snap, stack and co-resize windows").foregroundStyle(.secondary)
                    }
                }
                Group {
                    Text("Snapping").font(.headline)
                    Text("Drag a window by its title bar to a screen edge or corner. On a portrait display the top and bottom edges snap to the top and bottom halves.")
                }
                Group {
                    Text("Layouts (drag to the top centre)").font(.headline)
                    Text("Drag a window to the top centre of a display. A layout island drops down with seven layouts, the same on every display: quarters, left | right halves, ¼ ½ ¼, 3 columns, top / bottom halves, 3 rows and 4 rows. Hover a layout for 0.6 seconds (its bar fills) to pick it. It's saved for that display.")
                    Text("From then on, dragging any window near the top centre of that display shows the saved layout as a grid over the whole screen. Slots that already hold a snapped window are dimmed with the app's name, so you can fill the free ones window by window. Move to a zone and let go to snap there. Edge snapping is paused while the grid is up.")
                    Text("To change the layout, hover the \"Clear layout\" island at the top for one second until its bar fills. The island of layouts comes back so you can pick again. Saved layouts can also be cleared from the menu bar under Saved Layouts.")
                }
                Group {
                    Text("Your own layouts").font(.headline)
                    Text("Choose Layout Editor… in the menu bar. Click + for a new layout, then drag on the screen shape to draw zones. Edges snap to the grid (1/12 by default), so zones next to each other share an edge and resize together. Click a zone to select it, drag to move, drag its handles to resize, press Delete to remove it. Overlapping zones get an orange outline.")
                    Text("Choose whether a layout shows on all screens, landscape only or portrait only. Your layouts appear in the island after the seven defaults. Changes save as you go.")
                }
                Group {
                    Text("Snap Assist").font(.headline)
                    Text("After you drop a window into a slot of the grid, the other empty slots on that screen each list the windows open on your desktop (app icon, name and title). Click one to snap it into that slot, and keep going until every slot is filled. Esc, Skip or a click outside stops. Turn it off in the menu bar under Snap Assist.")
                }
                Group {
                    Text("Resizing snapped windows together").font(.headline)
                    Text("Windows snapped next to each other are linked. Resize one from the shared edge and its neighbour follows, or drag the handle on the line between them. ⌃⌥= and ⌃⌥- grow or shrink the focused window and its neighbours fill the space. Drag a window away to unlink it.")
                }
                Text("Keyboard shortcuts").font(.headline)
                Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 6) {
                    ForEach(Shortcut.defaults, id: \.action) { s in
                        GridRow {
                            Text(s.display).font(.system(.body, design: .monospaced))
                            Text(s.action.title)
                        }
                    }
                }
                Text("Thirds and two-thirds are columns on a landscape display and rows on a portrait display.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
