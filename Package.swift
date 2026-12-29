// swift-tools-version: 5.10
import PackageDescription

let package = Package(
  name: "GlassStats", platforms: [.macOS(.v13)],
  targets: [
    .target(name: "Metrics"),
    .executableTarget(name: "GlassStats", dependencies: ["Metrics"]),
    .testTarget(name: "GlassStatsTests", dependencies: ["GlassStats"]),
  ])
