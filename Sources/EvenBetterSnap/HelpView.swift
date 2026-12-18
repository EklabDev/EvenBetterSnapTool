import SnapCore
import SwiftUI

struct HelpView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Group {
                    Text("Snapping").font(.headline)
                    Text("Drag a window by its title bar to a screen edge or corner. On a portrait display the top and bottom edges snap to the top and bottom halves.")
                    Text("Drag a window to the top centre of any display to open the layout picker. Drop it on a zone: portrait displays offer 2, 3 or 4 rows; landscape displays offer columns and grids.")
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
