// Sensor keys adapted from exelban/stats Modules/CPU/readers.swift
import Foundation

struct Temperature {
  private var keys: [String]?
  private static let candidates: [String: [String]] = [
    "M1": ["Tp09", "Tp0T", "Tp01", "Tp05", "Tp0D", "Tp0H", "Tp0L", "Tp0P", "Tp0X", "Tp0b"],
    "M2": [
      "Tp1h", "Tp1t", "Tp1p", "Tp1l", "Tp01", "Tp05", "Tp09", "Tp0D", "Tp0X", "Tp0b", "Tp0f",
      "Tp0j",
    ],
    "M3": [
      "Te05", "Te0L", "Te0P", "Te0S", "Tf04", "Tf09", "Tf0A", "Tf0B", "Tf0D", "Tf0E", "Tf44",
      "Tf49", "Tf4A", "Tf4B", "Tf4D", "Tf4E",
    ],
    "M4": [
      "Te05", "Te09", "Te0H", "Te0S", "Tp01", "Tp05", "Tp09", "Tp0D", "Tp0V", "Tp0Y", "Tp0b",
      "Tp0e",
    ],
    "M5": [
      "Tp00", "Tp04", "Tp08", "Tp0C", "Tp0G", "Tp0K", "Tp0O", "Tp0R", "Tp0U", "Tp0X", "Tp0a",
      "Tp0d", "Tp0g", "Tp0j", "Tp0m", "Tp0p", "Tp0u", "Tp0y",
    ],
    "M6": [
      "Tp0j", "Tp0g", "Tp09", "Tp07", "Tp0m", "Tp0L", "Tp0I", "Tp0d", "Tp0E", "Tp0G", "Tp0b",
      "Tp05", "Te07", "Te08", "Te09", "Te0c", "Te0h", "Te0i",
    ],
  ]
  mutating func read() -> Int? {
    if keys == nil {
      var name = [CChar](repeating: 0, count: 256)
      var size = name.count
      sysctlbyname("machdep.cpu.brand_string", &name, &size, nil, 0)
      let brand = String(cString: name)
      let candidates = Self.candidates.first { brand.contains($0.key) }?.value
      let valid = (candidates ?? ["TC0D", "TC0E", "TC0F", "TC0P", "TC0H"]).filter {
        (10...120).contains(SMC.shared.getValue($0) ?? 0)
      }
      keys = candidates == nil ? Array(valid.prefix(1)) : valid
    }
    let values = (keys ?? []).compactMap { SMC.shared.getValue($0) }.filter {
      (10...120).contains($0)
    }
    guard !values.isEmpty else {
      keys = nil
      return nil
    }
    return Int((values.reduce(0, +) / Double(values.count)).rounded())
  }
}
