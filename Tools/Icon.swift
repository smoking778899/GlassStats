import AppKit

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
  for factor in [1, 2] {
    let pixels = size * factor
    let bitmap = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
      samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
      bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    let scale = CGFloat(pixels) / 100
    NSGraphicsContext.current!.cgContext.scaleBy(x: scale, y: scale)
    let tile = NSBezierPath(
      roundedRect: NSRect(x: 8, y: 8, width: 84, height: 84), xRadius: 20, yRadius: 20)
    let violet = NSColor(srgbRed: 0.32, green: 0.15, blue: 0.84, alpha: 1)
    let sky = NSColor(srgbRed: 0.09, green: 0.78, blue: 1, alpha: 1)
    NSGradient(starting: violet, ending: sky)!.draw(in: tile, angle: 55)
    NSColor.white.withAlphaComponent(0.5).setStroke()
    tile.stroke()
    let wave = NSBezierPath()
    wave.move(to: NSPoint(x: 19, y: 48))
    for (x, y) in [(33, 48), (43, 72), (56, 28), (67, 54), (81, 54)] {
      wave.line(to: NSPoint(x: x, y: y))
    }
    wave.lineWidth = 7
    wave.lineJoinStyle = .round
    wave.lineCapStyle = .round
    NSColor.white.setStroke()
    wave.stroke()
    NSGraphicsContext.restoreGraphicsState()
    let file = "icon_\(size)x\(size)" + (factor == 2 ? "@2x" : "") + ".png"
    try bitmap.representation(using: .png, properties: [:])!.write(
      to: folder.appendingPathComponent(file))
  }
}
