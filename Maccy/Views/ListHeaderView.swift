import AppKit
import Defaults
import KeyboardShortcuts
import SwiftUI

struct ListHeaderView: View {
  @FocusState.Binding var searchFocused: Bool
  @Binding var searchQuery: String

  @Environment(AppState.self) private var appState
  @Environment(\.scenePhase) private var scenePhase

  @Default(.showTitle) private var showTitle

  var body: some View {
    HStack {
      if showTitle {
        Text("Maccy")
          .foregroundStyle(.secondary)
          .padding(.leading, 5)
          .contentShape(Rectangle())
          .overlay(WindowDragHandle())
      }

      SearchFieldView(placeholder: "search_placeholder", query: $searchQuery)
        .focused($searchFocused)
        .frame(maxWidth: .infinity)
        .onChange(of: scenePhase) {
          if scenePhase == .background && !searchQuery.isEmpty {
            searchQuery = ""
          }
        }
        // Only reliable way to disable the cursor. allowsHitTesting() does not work
        .offset(y: appState.searchVisible ? 0 : -Popup.itemHeight)
    }
  }
}

private struct WindowDragHandle: NSViewRepresentable {
  final class DragNSView: NSView {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
      true
    }

    override func mouseDown(with event: NSEvent) {
      if let draggable = window as? WindowTitleDraggable {
        draggable.beginTitleDrag(with: event)
      } else {
        window?.performDrag(with: event)
      }
    }
  }

  func makeNSView(context: Context) -> DragNSView {
    DragNSView()
  }

  func updateNSView(_ nsView: DragNSView, context: Context) {}
}
