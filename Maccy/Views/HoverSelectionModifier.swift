import AppKit
import SwiftUI

private struct HoverSelectionModifier: ViewModifier {
  @Environment(AppState.self) private var appState
  var id: UUID

  private func handleHover() {
    guard !appState.popup.isClosed() else { return }
    if !appState.navigator.isDragAndDropInProgress {
      if !appState.navigator.isKeyboardNavigating && !appState.navigator.isMultiSelectInProgress {
        appState.navigator.selectWithoutScrolling(id: id)
      } else {
        appState.navigator.hoverSelectionWhileKeyboardNavigating = id
      }
    }
  }

  func body(content: Content) -> some View {
    content.background(
      HoverTrackingView(onHoverEnter: handleHover)
    )
  }
}

private struct HoverTrackingView: NSViewRepresentable {
  let onHoverEnter: () -> Void

  final class TrackingNSView: NSView {
    var onHoverEnter: (() -> Void)?
    private var trackingArea: NSTrackingArea?

    override func updateTrackingAreas() {
      super.updateTrackingAreas()
      if let trackingArea {
        removeTrackingArea(trackingArea)
      }
      let options: NSTrackingArea.Options = [
        .activeAlways,
        .inVisibleRect,
        .mouseEnteredAndExited
      ]
      let area = NSTrackingArea(rect: .zero, options: options, owner: self, userInfo: nil)
      addTrackingArea(area)
      trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
      super.mouseEntered(with: event)
      onHoverEnter?()
    }
  }

  func makeNSView(context: Context) -> TrackingNSView {
    let view = TrackingNSView()
    view.onHoverEnter = onHoverEnter
    return view
  }

  func updateNSView(_ nsView: TrackingNSView, context: Context) {
    nsView.onHoverEnter = onHoverEnter
  }
}

extension View {
  func hoverSelectionId(_ id: UUID) -> some View {
    modifier(HoverSelectionModifier(id: id))
  }
}
