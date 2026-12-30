import Foundation

// Stats Net/ProcessReader, adapted to keep one nettop alive only while visible.
// -d emits cumulative values first, then deltas separated by CSV headers.
func parseNetwork(_ line: Substring, seconds: Double) -> Entry? {
  let fields = line.split(separator: ",")
  guard fields.count >= 3, seconds > 0, let input = Double(fields[1]),
    let output = Double(fields[2]), input >= 0, output >= 0, input + output > 0,
    let dot = fields[0].lastIndex(of: "."),
    let pid = Int32(fields[0][fields[0].index(after: dot)...])
  else { return nil }
  let rate = Rate(down: input / seconds, up: output / seconds)
  return Entry(pid: pid, value: rate.total, name: String(fields[0][..<dot]), rate: rate)
}

final class NetworkReader {
  private let process = Process()
  private let pipe = Pipe()
  // A menu extra inherits EOF on stdin. nettop polls that EOF in a tight loop.
  // Hold a silent pipe open for the entire lifetime of the child.
  private let input = Pipe()
  private var batch = Data()
  private var pending: DispatchWorkItem?
  private var baseline = false
  private var last = 0.0
  private let deliver: ([Entry]) -> Void
  init(queue: DispatchQueue, deliver: @escaping ([Entry]) -> Void) {
    self.deliver = deliver
    process.executableURL = URL(fileURLWithPath: "/usr/bin/nettop")
    process.arguments = ["-P", "-L", "0", "-n", "-d", "-s", "2", "-J", "bytes_in,bytes_out"]
    process.environment = ["NSUnbufferedIO": "YES", "LC_ALL": "C"]
    process.standardInput = input
    process.standardOutput = pipe
    process.standardError = FileHandle.nullDevice
    pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
      let bytes = handle.availableData
      if bytes.isEmpty {
        handle.readabilityHandler = nil
        return
      }
      queue.async { [weak self] in
        guard let self else { return }
        self.batch.append(bytes)
        self.pending?.cancel()
        let item = DispatchWorkItem { [weak self] in self?.flush() }
        self.pending = item
        queue.asyncAfter(deadline: .now() + 0.08, execute: item)
      }
    }
    do { try process.run() } catch {
      stop()
      deliver([])
    }
  }
  private func flush() {
    guard let end = batch.lastIndex(of: 10) else { return }
    let text = String(decoding: batch[...end], as: UTF8.self)
    batch.removeSubrange(...end)
    let now = ProcessInfo.processInfo.systemUptime
    let elapsed = now - last
    guard text.contains("bytes_in") else { return }
    last = now
    guard baseline else {
      baseline = true
      return
    }
    deliver(
      topProcesses(text.split(separator: "\n").compactMap { parseNetwork($0, seconds: elapsed) }))
  }
  func stop() {
    pending?.cancel()
    pipe.fileHandleForReading.readabilityHandler = nil
    if process.isRunning { process.terminate() }
  }
}
