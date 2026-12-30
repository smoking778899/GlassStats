import AppKit

func percent(_ n: Int?) -> String { n.map { "\($0)%" } ?? "—" }
func speed(_ bytes: Double, compact: Bool = false) -> String {
  let scale = bytes >= 1e9 ? 1e9 : bytes >= 1e6 ? 1e6 : bytes >= 1000 ? 1000.0 : 1
  let unit = scale == 1e9 ? "G" : scale == 1e6 ? "M" : scale == 1000 ? "K" : ""
  let value = bytes / scale
  let number = String(format: value < 10 && scale > 1 ? "%.1f" : "%.0f", value)
  return number + (compact ? "" : " ") + unit + "B/s"
}
func capacity(_ bytes: Double) -> String {
  if bytes >= 1e12 { return String(format: "%.2f TB", bytes / 1e12) }
  if bytes >= 1e9 { return String(format: bytes >= 100e9 ? "%.0f GB" : "%.1f GB", bytes / 1e9) }
  return String(format: "%.0f MB", bytes / 1e6)
}
extension Snapshot {
  var heat: String { temperature.map { "\($0)°C" } ?? "—" }
  var color: NSColor {
    switch level {
    case 1: return .systemGreen
    case 2: return .systemOrange
    case 4: return .systemRed
    default: return .systemGray
    }
  }
}

class Drawing: NSView {
  override var isFlipped: Bool { true }
  private var symbols = [String: NSImage]()
  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    if !(self is Strip) { needsDisplay = true }
  }
  func text(
    _ text: String, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ size: CGFloat = 13,
    _ weight: NSFont.Weight = .regular, _ color: NSColor = .labelColor, _ right: Bool = false
  ) {
    let font = NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
    let style = NSMutableParagraphStyle()
    style.alignment = right ? .right : .left
    style.lineBreakMode = .byTruncatingTail
    (text as NSString).draw(
      in: NSRect(x: x, y: y, width: w, height: size * 1.5 + 2),
      withAttributes: [.font: font, .foregroundColor: color, .paragraphStyle: style])
  }
  func dot(_ x: CGFloat, _ y: CGFloat, _ color: NSColor) {
    color.setFill()
    NSBezierPath(ovalIn: NSRect(x: x, y: y, width: 8, height: 8)).fill()
  }
  func symbol(
    _ name: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ color: NSColor = .labelColor
  ) {
    let key =
      name + String(describing: size) + effectiveAppearance.name.rawValue + color.description
    if symbols[key] == nil {
      let config = NSImage.SymbolConfiguration(paletteColors: [color])
      guard
        let source = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
          .withSymbolConfiguration(config)
      else { return }
      let factor = size / max(source.size.width, source.size.height)
      let w = source.size.width * factor
      let h = source.size.height * factor
      let bitmap = NSImage(size: NSSize(width: size, height: size))
      bitmap.lockFocus()
      source.draw(in: NSRect(x: (size - w) / 2, y: (size - h) / 2, width: w, height: h))
      bitmap.unlockFocus()
      symbols[key] = bitmap
    }
    guard let img = symbols[key] else { return }
    let factor = size / max(img.size.width, img.size.height)
    let w = img.size.width * factor
    let h = img.size.height * factor
    img.draw(
      in: NSRect(x: x + (size - w) / 2, y: y + (size - h) / 2, width: w, height: h), from: .zero,
      operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
  }
}

final class Strip: Drawing {
  private var values: [String] = []
  private var frames = [NSAppearance.Name: NSImage]()
  private var level = -1
  private var signal = NSColor.systemGray
  override func hitTest(_ point: NSPoint) -> NSView? { nil }
  func update(_ s: Snapshot) {
    let labels = [
      percent(s.cpu), s.heat, percent(s.pressure), percent(s.disk),
      speed(s.rate.down, compact: true), speed(s.rate.up, compact: true),
    ]
    guard labels != values || level != s.level else { return }
    frames.removeAll(keepingCapacity: true)
    values = labels
    level = s.level
    signal = s.color
    superview?.setAccessibilityLabel(
      "CPU \(labels[0])，温度 \(labels[1])，内存压力 \(labels[2])，磁盘已用 \(labels[3])，上传 \(labels[5])，下载 \(labels[4])"
    )
    needsDisplay = true
  }
  override func draw(_ dirtyRect: NSRect) {
    guard values.count == 6, bounds.width > 0, bounds.height > 0 else { return }
    let style = effectiveAppearance.name
    if frames[style]?.size != bounds.size {
      let rendered = NSImage(size: bounds.size)
      rendered.lockFocusFlipped(true)
      render()
      rendered.unlockFocus()
      frames[style] = rendered
    }
    frames[style]?.draw(
      in: bounds, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil
    )
  }
  // Keep the columns stationary. Only squeeze unusually long readings (100%, 105°C).
  private func reading(_ label: String, x: CGFloat, y: CGFloat, width: CGFloat, size: CGFloat = 12)
  {
    let font = NSFont.monospacedDigitSystemFont(ofSize: size, weight: .medium)
    let attributes: [NSAttributedString.Key: Any] = [
      .font: font, .foregroundColor: NSColor.labelColor,
    ]
    let value = label as NSString
    let natural = value.size(withAttributes: attributes).width
    if natural > width, let context = NSGraphicsContext.current?.cgContext {
      context.saveGState()
      context.translateBy(x: x, y: y)
      context.scaleBy(x: width / natural, y: 1)
      value.draw(at: .zero, withAttributes: attributes)
      context.restoreGState()
    } else {
      value.draw(at: NSPoint(x: x, y: y), withAttributes: attributes)
    }
  }

  private func render() {
    let y = bounds.midY
    if bounds.width < MenuPlacement.compactWidth {
      reading(values[0], x: 0, y: y - 7, width: bounds.width, size: 11)
      return
    }
    let compact = bounds.width < MenuPlacement.fullWidth
    if compact {
      reading("CPU " + values[0], x: 1, y: y - 12, width: 46, size: 10)
      reading(values[1], x: 1, y: y - 1, width: 46, size: 10)
      dot(51, y - 9, signal)
      reading(values[2], x: 62, y: y - 12, width: 29, size: 10)
      symbol("internaldrive", 49, y, 12)
      reading(values[3], x: 62, y: y - 1, width: 29, size: 10)
    } else {
      symbol("cpu", 1, y - 8, 16)
      reading(values[0], x: 18, y: y - 8, width: 29)
      symbol("thermometer.medium", 47, y - 8, 16)
      reading(values[1], x: 61, y: y - 8, width: 33)
      symbol("memorychip", 96, y - 8, 16)
      dot(113, y - 4, signal)
      reading(values[2], x: 123, y: y - 8, width: 29)
      symbol("internaldrive", 154, y - 8, 16)
      reading(values[3], x: 171, y: y - 8, width: 29)
    }
    let networkX: CGFloat = compact ? 94 : 202
    reading("↑ " + values[5], x: networkX, y: y - 12, width: bounds.width - networkX - 1, size: 10)
    reading("↓ " + values[4], x: networkX, y: y - 1, width: bounds.width - networkX - 1, size: 10)
  }
}

final class Dashboard: Drawing {
  static let inset: CGFloat = 8
  static let outerRadius: CGFloat = 16
  static let cardRadius: CGFloat = 9
  static let cardWidth: CGFloat = 372
  static let rowHeight: CGFloat = 22
  static let listHeight = 29 + CGFloat(processLimit) * rowHeight
  static let usageHeight = 67 + listHeight
  static let networkHeight = 74 + listHeight
  static let cpuY: CGFloat = 41
  static let memoryY = cpuY + usageHeight + 6
  static let networkY = memoryY + usageHeight + 6
  static let diskY = networkY + networkHeight + 6
  static let size = NSSize(width: cardWidth + 2 * inset, height: diskY + 76 + inset)
  private var s = Snapshot()
  private var icons: [Int32: (String, NSImage)] = [:]
  private var blue: NSColor { .systemBlue }
  private var purple: NSColor { .systemPurple }
  private var muted: NSColor { .secondaryLabelColor }
  private var dark: Bool { effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua }
  func update(_ value: Snapshot) {
    s = value
    let rows = s.processors + s.memory + s.traffic
    let pids = Set(rows.map { $0.pid })
    if icons.count > 64 { icons = icons.filter { pids.contains($0.key) } }
    for r in rows where icons[r.pid] == nil {
      let app = NSRunningApplication(processIdentifier: r.pid)
      var buf = [CChar](repeating: 0, count: 512)
      let length = proc_name(r.pid, &buf, UInt32(buf.count))
      let name = app?.localizedName ?? (length > 0 ? String(cString: buf) : r.name)
      var icon = app?.icon
      if icon == nil {
        var path = [CChar](repeating: 0, count: 4096)
        if proc_pidpath(r.pid, &path, UInt32(path.count)) > 0 {
          let executable = String(cString: path)
          if let range = executable.range(of: ".app/") {
            icon = NSWorkspace.shared.icon(
              forFile: String(executable[..<range.lowerBound]) + ".app")
          }
        }
      }
      if let source = icon {
        let size = NSSize(width: 20, height: 20)
        let small = NSImage(size: size)
        small.lockFocus()
        source.draw(in: NSRect(origin: .zero, size: size))
        small.unlockFocus()
        icon = small
      }
      icons[r.pid] = (name.isEmpty ? "PID \(r.pid)" : name, icon ?? NSImage())
    }
    setAccessibilityElement(true)
    setAccessibilityLabel(
      "系统概览。CPU \(percent(s.cpu))，\(s.heat)，内存压力 \(percent(s.pressure))，硬盘剩余 \(capacity(s.free))。"
        + rows.map { icons[$0.pid]?.0 ?? "" }.joined(separator: "，"))
    needsDisplay = true
  }
  func clear() {
    icons.removeAll()
    s = Snapshot()
  }
  private func card(
    _ title: String, _ icon: String, _ y: CGFloat, _ h: CGFloat, _ color: NSColor = .labelColor
  ) {
    let box = NSBezierPath(
      roundedRect: NSRect(x: 0, y: y, width: Self.cardWidth, height: h), xRadius: Self.cardRadius,
      yRadius: Self.cardRadius)
    (dark ? NSColor.black.withAlphaComponent(0.19) : NSColor.white.withAlphaComponent(0.37))
      .setFill()
    box.fill()
    NSColor.white.withAlphaComponent(dark ? 0.14 : 0.5).setStroke()
    box.lineWidth = 0.7
    box.stroke()
    symbol(icon, 15, y + 8, 17, color)
    text(title, 39, y + 7, 138, 14, .semibold)
  }
  private func graph(_ values: [Double], _ rect: NSRect, _ color: NSColor, _ maximum: Double = 100)
  {
    guard values.count > 0 else { return }
    let path = NSBezierPath()
    let step = rect.width / 59
    let x = rect.maxX - step * CGFloat(values.count - 1)
    for (index, value) in values.enumerated() {
      let point = NSPoint(
        x: x + CGFloat(index) * step, y: rect.maxY - min(value / maximum, 1) * rect.height)
      if index == 0 { path.move(to: point) } else { path.line(to: point) }
    }
    path.lineJoinStyle = .round
    path.lineWidth = 1.65
    color.setStroke()
    path.stroke()
    let tip = path.currentPoint
    color.setFill()
    NSBezierPath(ovalIn: NSRect(x: tip.x - 2.5, y: tip.y - 2.5, width: 5, height: 5)).fill()
    path.line(to: NSPoint(x: rect.maxX, y: rect.maxY))
    path.line(to: NSPoint(x: x, y: rect.maxY))
    path.close()
    NSGradient(starting: color.withAlphaComponent(0.27), ending: color.withAlphaComponent(0.01))?
      .draw(in: path, angle: 90)
  }
  private func list(_ entries: [Entry], _ y: CGFloat, _ type: Int, _ ready: Bool) {
    NSColor.separatorColor.setFill()
    NSRect(x: 16, y: y, width: 340, height: 0.6).fill()
    text(["CPU 占用最高的进程", "内存占用最高的进程", "带宽占用最高的进程"][type], 16, y + 4, 185, 12, .medium, muted)
    if type == 2 { text("↓ 下载", 180, y + 4, 87, 12, .medium, blue, true) }
    text(
      ["占用率", "内存", "↑ 上传"][type], 267, y + 4, 89, 12, .medium, type == 2 ? purple : muted, true)
    if entries.isEmpty { text(ready ? "暂无活动进程" : "正在采样…", 16, y + 35, 220, 13, .regular, muted) }
    for (i, r) in entries.prefix(processLimit).enumerated() {
      let top = y + 26 + CGFloat(i) * Self.rowHeight
      guard let (name, icon) = icons[r.pid] else { continue }
      if icon.size.width == 0 {
        symbol("gearshape.fill", 17, top - 1, 18, muted)
      } else {
        icon.draw(
          in: NSRect(x: 16, y: top - 2, width: 20, height: 20), from: .zero, operation: .sourceOver,
          fraction: 1, respectFlipped: true, hints: nil)
      }
      text(name, 42, top, type == 2 ? 135 : 218)
      if type == 2 { text(speed(r.rate.down), 178, top, 89, 13, .medium, .labelColor, true) }
      let value =
        type == 0
        ? String(format: "%.1f%%", r.value) : type == 1 ? capacity(r.value) : speed(r.rate.up)
      text(value, 267, top, 89, 13, .medium, .labelColor, true)
    }
  }
  override func draw(_ dirtyRect: NSRect) {
    // All drawing coordinates start at the cards’ left edge.
    guard let context = NSGraphicsContext.current?.cgContext else { return }
    context.saveGState()
    defer { context.restoreGState() }
    context.translateBy(x: Self.inset, y: 0)
    symbol("waveform.path.ecg", 5, 11, 21)
    text("系统概览", 32, 10, 140, 16, .semibold)
    text("最近 60 秒", 195, 13, 105, 12, .medium, muted, true)
    card("CPU", "cpu", Self.cpuY, Self.usageHeight, blue)
    symbol("thermometer.medium", 284, Self.cpuY + 8, 16)
    text(s.heat, 300, Self.cpuY + 7, 56, 14, .semibold, .labelColor, true)
    text(percent(s.cpu), 16, Self.cpuY + 30, 98, 27, .semibold)
    graph(s.history.map { $0.cpu }, NSRect(x: 121, y: Self.cpuY + 33, width: 232, height: 29), blue)
    list(s.processors, Self.cpuY + 67, 0, s.scanned)
    card("内存压力", "memorychip", Self.memoryY, Self.usageHeight, s.color)
    let ram = Double(ProcessInfo.processInfo.physicalMemory)
    text(
      "已用 " + String(format: "%.1f GB", s.used / 1_073_741_824) + " / "
        + String(format: "%.0f GB", ram / 1_073_741_824), 130, Self.memoryY + 9, 226, 12, .medium,
      muted, true)
    dot(16, Self.memoryY + 43, s.color)
    text(percent(s.pressure), 31, Self.memoryY + 31, 91, 25, .semibold)
    if s.pressure != nil {
      graph(
        s.history.map { $0.pressure }, NSRect(x: 125, y: Self.memoryY + 33, width: 228, height: 29),
        s.color)
    }
    list(s.memory, Self.memoryY + 67, 1, true)
    card("实时网速", "wifi", Self.networkY, Self.networkHeight)
    text("↓ " + speed(s.rate.down), 138, Self.networkY + 8, 109, 13, .semibold, blue, true)
    text("↑ " + speed(s.rate.up), 247, Self.networkY + 8, 109, 13, .semibold, purple, true)
    let rect = NSRect(x: 17, y: Self.networkY + 33, width: 337, height: 34)
    let peak = max(1000, s.history.map { max($0.rate.down, $0.rate.up) }.max() ?? 0)
    graph(s.history.map { $0.rate.down }, rect, blue, peak)
    graph(s.history.map { $0.rate.up }, rect, purple, peak)
    list(s.traffic, Self.networkY + 74, 2, s.trafficReady)
    card("硬盘剩余", "internaldrive", Self.diskY, 76)
    guard let disk = s.disk else {
      text("—", 330, Self.diskY + 8, 25)
      return
    }
    text(
      capacity(s.free) + " / " + capacity(s.capacity), 122, Self.diskY + 6, 234, 15, .semibold,
      .labelColor,
      true)
    NSColor.quaternaryLabelColor.setFill()
    NSBezierPath(
      roundedRect: NSRect(x: 16, y: Self.diskY + 33, width: 340, height: 7), xRadius: 3.5,
      yRadius: 3.5
    ).fill()
    let bar = NSBezierPath(
      roundedRect: NSRect(
        x: 16, y: Self.diskY + 33, width: 340 * (1 - s.free / s.capacity), height: 7),
      xRadius: 3.5, yRadius: 3.5)
    NSGradient(starting: blue, ending: purple)?.draw(in: bar, angle: 0)
    text("已用 " + capacity(s.capacity - s.free), 16, Self.diskY + 48, 180, 12, .medium, muted)
    text("剩余 \(100-disk)%", 215, Self.diskY + 48, 141, 12, .medium, muted, true)
  }
}
