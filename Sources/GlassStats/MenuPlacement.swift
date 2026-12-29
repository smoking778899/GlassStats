import Foundation

enum MenuPlacement {
  static let fullWidth: CGFloat = 254
  static let compactWidth: CGFloat = 150
  static let name = "GlassStats"
  static let positionKey = "NSStatusItem Preferred Position " + name

  // Use the same AppKit position convention as Stats. A smaller distance is
  // closer to the clock. Preserve any position saved by a subsequent ⌘-drag.
  static func prepare(in defaults: UserDefaults) {
    if defaults.object(forKey: positionKey) == nil {
      defaults.set(1, forKey: positionKey)
    }
  }

  // Measure the stable safe area, not the item's transient overflow coordinates.
  // Reserve room for the clock, Control Center, status indicators and chevrons.
  static func width(rightArea: CGFloat, compact: Bool) -> CGFloat {
    let available = rightArea - 264
    if !compact && available >= fullWidth { return fullWidth }
    return available >= compactWidth ? compactWidth : 32
  }
}
