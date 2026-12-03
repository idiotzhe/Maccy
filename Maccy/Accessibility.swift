import AppKit

struct Accessibility {
  @discardableResult
  static func check() -> Bool {
    // Use the option's string value to avoid the SDK's mutable C global in Swift 6.
    let options = ["AXTrustedCheckOptionPrompt": true]
    return AXIsProcessTrustedWithOptions(options as CFDictionary)
  }
}
