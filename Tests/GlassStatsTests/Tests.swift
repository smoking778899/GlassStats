import AppKit
import Metrics
import XCTest

@testable import GlassStats

final class MetricTests: XCTestCase {
  func testTicks() {
    var a = Totals()
    var b = Totals()
    XCTAssertNil(cpuLoad(a, b))
    a.busy = UInt32.max - 1
    b.busy = 1
    b.idle = 9
    XCTAssertEqual(cpuLoad(a, b), 25)
  }
  func testTraffic() {
    var a = Totals()
    var b = Totals()
    a.received = 10
    b.received = 20
    b.sent = 6
    XCTAssertEqual(Rate.delta(a, b, seconds: 2), Rate(down: 5, up: 3))
    XCTAssertEqual(Rate.delta(b, a, seconds: 1), Rate())
    XCTAssertEqual(Rate.delta(a, b, seconds: 0), Rate())
  }
  func testParse() {
    let item = parseNetwork("com.example.App.312,96,54,", seconds: 2)
    XCTAssertEqual(item?.pid, 312)
    XCTAssertEqual(item?.name, "com.example.App")
    XCTAssertEqual(item?.rate, Rate(down: 48, up: 27))
    XCTAssertNil(parseNetwork(",bytes_in,bytes_out,", seconds: 1))
    XCTAssertNil(parseNetwork("app.1,0,0,", seconds: 1))
  }
  func testRanks() {
    let values = [5, 0, 9, 1, 9, 4, 7]
    let rows = values.enumerated().map { Entry(pid: Int32($0.offset), value: Double($0.element)) }
    XCTAssertEqual(topProcesses(rows).map { $0.pid }, [2, 4, 6, 0, 5])
    XCTAssertEqual(topProcesses(Array(rows.prefix(3))).map { $0.pid }, [2, 0])
    XCTAssertTrue(topProcesses([]).isEmpty)
  }
  func testUnits() {
    XCTAssertEqual(speed(8_400_000), "8.4 MB/s")
    XCTAssertEqual(speed(60_000, compact: true), "60KB/s")
    XCTAssertEqual(percent(nil), "—")
  }
}

final class LayoutTests: XCTestCase {
  func testPreferredPositionOnlySeededOnce() throws {
    let suite = "GlassStatsTests." + UUID().uuidString
    let prefs = try XCTUnwrap(UserDefaults(suiteName: suite))
    defer { prefs.removePersistentDomain(forName: suite) }
    MenuPlacement.prepare(in: prefs)
    XCTAssertEqual(prefs.integer(forKey: MenuPlacement.positionKey), 1)
    prefs.set(265, forKey: MenuPlacement.positionKey)
    MenuPlacement.prepare(in: prefs)
    XCTAssertEqual(prefs.integer(forKey: MenuPlacement.positionKey), 265)
  }

  func testWidthOnNotchedScreens() {
    XCTAssertEqual(MenuPlacement.width(rightArea: 663.5, compact: false), 254)
    XCTAssertEqual(MenuPlacement.width(rightArea: 663.5, compact: true), 150)
    XCTAssertEqual(MenuPlacement.width(rightArea: 510, compact: false), 150)
    XCTAssertEqual(MenuPlacement.width(rightArea: 410, compact: false), 32)
  }

  @MainActor func testMenuWidths() throws {
    _ = NSApplication.shared
    var snapshot = Snapshot()
    snapshot.cpu = 24
    snapshot.temperature = 48
    snapshot.pressure = 32
    snapshot.level = 1
    snapshot.disk = 64
    snapshot.rate = Rate(down: 8_400_000, up: 1_200_000)
    let strip = Strip()
    strip.appearance = NSAppearance(named: .darkAqua)
    for extreme in [false, true] {
      if extreme {
        snapshot.cpu = 100
        snapshot.temperature = 105
        snapshot.pressure = 100
        snapshot.disk = 100
        snapshot.rate = Rate(down: 999_000_000, up: 999_999)
      }
      for width in [254, 150, 32] {
        strip.frame = NSRect(x: 0, y: 0, width: width, height: 22)
        strip.update(snapshot)
        let image = NSImage(size: strip.frame.size)
        image.lockFocusFlipped(true)
        NSColor.darkGray.setFill()
        strip.bounds.fill()
        strip.effectiveAppearance.performAsCurrentDrawingAppearance { strip.draw(strip.bounds) }
        image.unlockFocus()
        let rep = try XCTUnwrap(NSBitmapImageRep(data: try XCTUnwrap(image.tiffRepresentation)))
        XCTAssertGreaterThanOrEqual(rep.pixelsWide, width)
        if let path = ProcessInfo.processInfo.environment["GLASS_PREVIEW"] {
          let png = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
          try png.write(
            to: URL(fileURLWithPath: path).appendingPathComponent(
              (extreme ? "max-" : "") + "menu-\(width).png"))
        }
      }
    }
  }
}
