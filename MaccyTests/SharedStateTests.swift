import Defaults
import SwiftUI
import Testing
@testable import Maccy

@Suite(.serialized)
enum SharedStateTests {}

extension SharedStateTests {
  @MainActor
  struct WindowPinTests {
    @Test("Pinned windows remain visible after yielding keyboard focus")
    func pinnedWindowYieldsFocus() {
      withPanel(isPinned: true) { panel in
        #expect(panel.isKeyWindow)
        let frame = panel.frame

        let selectedId = UUID()
        AppState.shared.popup.lastPinnedSelectedItemId = selectedId

        panel.releaseKeyboardFocus()

        #expect(!panel.isKeyWindow)
        #expect(panel.isVisible)
        #expect(panel.isPresented)
        #expect(panel.frame == frame)
        #expect(AppState.shared.popup.lastPinnedSelectedItemId == selectedId)

        panel.close()
        #expect(!panel.isPresented)
        #expect(AppState.shared.popup.isPinned)
        #expect(AppState.shared.popup.lastPinnedSelectedItemId == nil)
      }
    }

    @Test("Unpinning clears the last clicked pinned item marker")
    func unpinningClearsLastClickedMarker() {
      let popup = AppState.shared.popup
      let savedPin = popup.isPinned
      let savedLastId = popup.lastPinnedSelectedItemId
      defer {
        popup.isPinned = savedPin
        popup.lastPinnedSelectedItemId = savedLastId
      }

      popup.isPinned = true
      popup.lastPinnedSelectedItemId = UUID()
      #expect(popup.lastPinnedSelectedItemId != nil)

      popup.isPinned = false
      #expect(popup.lastPinnedSelectedItemId == nil)
    }

    @Test("Unpinned windows still close when keyboard focus is lost")
    func unpinnedWindowClosesOnFocusLoss() {
      withPanel(isPinned: false) { panel in
        panel.resignKey()
        #expect(!panel.isPresented)
        #expect(!panel.isVisible)
      }
    }

    private func withPanel(isPinned: Bool, test: (FloatingPanel<EmptyView>) -> Void) {
      let popup = AppState.shared.popup
      let savedPin = popup.isPinned
      let savedSize = Defaults[.windowSize]
      popup.isPinned = isPinned
      let panel = FloatingPanel(
        contentRect: NSRect(x: 0, y: 0, width: 400, height: 300),
        onClose: {}
      ) {
        EmptyView()
      }
      defer {
        panel.close()
        popup.isPinned = savedPin
        Defaults[.windowSize] = savedSize
      }
      panel.open(height: 300, at: .center)
      test(panel)
    }
  }
}
