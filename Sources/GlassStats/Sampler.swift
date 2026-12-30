import AppKit
import Metrics

struct Rate: Equatable {
  var down = 0.0, up = 0.0
  var total: Double { down + up }
  static func delta(_ a: Totals, _ b: Totals, seconds: Double) -> Rate {
    guard seconds > 0, b.received >= a.received, b.sent >= a.sent else { return Rate() }
    return Rate(
      down: Double(b.received - a.received) / seconds, up: Double(b.sent - a.sent) / seconds)
  }
}
struct Entry {
  let pid: Int32
  let value: Double
  var name = ""
  var rate = Rate()
}
struct Snapshot {
  var cpu: Int?, temperature: Int?, pressure: Int?, disk: Int?
  var level = 0, used = 0.0, capacity = 0.0, free = 0.0
  var rate = Rate()
  var history: [(cpu: Double, pressure: Double, rate: Rate)] = []
  var processors: [Entry] = [], memory: [Entry] = [], traffic: [Entry] = []
  var scanned = false, trafficReady = false
}
func cpuLoad(_ a: Totals, _ b: Totals) -> Int? {
  let busy = Double(b.busy &- a.busy)
  let ticks = busy + Double(b.idle &- a.idle)
  return ticks > 0 ? Int((100 * busy / ticks).rounded()) : nil
}
let processLimit = 5

func topProcesses(_ entries: [Entry]) -> [Entry] {
  var best: [Entry] = []
  for e in entries where e.value > 0 {
    let i =
      best.firstIndex { $0.value < e.value || ($0.value == e.value && $0.pid > e.pid) }
      ?? best.count
    if i < processLimit {
      best.insert(e, at: i)
      if best.count > processLimit { best.removeLast() }
    }
  }
  return best
}

final class Sampler {
  private let queue = DispatchQueue(label: "GlassStats.metrics", qos: .utility)
  private var timer: DispatchSourceTimer?
  private var temperature = Temperature()
  private var last: (Totals, Double)?
  private var tick = 0
  private var data = Snapshot()
  private var visible = false
  private var previous: [Int32: TaskSample] = [:]
  private var lastScan = 0.0
  private var buffer = [TaskSample](repeating: TaskSample(), count: 8192)
  private var network: NetworkReader?
  private let receive: (Snapshot) -> Void
  private let nanos: Double = {
    var t = mach_timebase_info_data_t()
    mach_timebase_info(&t)
    return Double(t.numer) / Double(t.denom)
  }()
  init(_ receive: @escaping (Snapshot) -> Void) { self.receive = receive }
  func start() {
    queue.async { [self] in
      guard timer == nil else { return }
      tick = 0
      let source = DispatchSource.makeTimerSource(queue: queue)
      source.schedule(deadline: .now(), repeating: 1, leeway: .milliseconds(120))
      source.setEventHandler { [weak self] in self?.sample() }
      timer = source
      source.resume()
    }
  }
  func stop() {
    queue.sync {
      timer?.cancel()
      timer = nil
      resetPanel()
      last = nil
      data = Snapshot()
    }
  }
  func expand(_ show: Bool) {
    queue.async { [self] in
      guard visible != show else { return }
      if !show {
        resetPanel()
        return
      }
      visible = true
      scan(ProcessInfo.processInfo.systemUptime)
      network = NetworkReader(queue: queue) { [weak self] list in
        self?.data.traffic = list
        self?.data.trafficReady = true
      }
      publish()
    }
  }
  private func resetPanel() {
    visible = false
    network?.stop()
    network = nil
    previous.removeAll()
    lastScan = 0
    data.processors = []
    data.memory = []
    data.traffic = []
    data.scanned = false
    data.trafficReady = false
  }
  private func publish() {
    let snapshot = data
    DispatchQueue.main.async { [receive] in receive(snapshot) }
  }
  private func sample() {
    let now = ProcessInfo.processInfo.systemUptime
    let t = totals()
    if let (prior, time) = last {
      data.cpu = cpuLoad(prior, t)
      data.rate = Rate.delta(prior, t, seconds: now - time)
    }
    last = (t, now)
    data.pressure = t.pressure >= 0 ? Int(t.pressure) : nil
    data.level = Int(t.level)
    data.used = Double(t.used)
    if tick % 3 == 0 { data.temperature = temperature.read() }
    if tick % 60 == 0,
      let values = try? URL(fileURLWithPath: "/System/Volumes/Data").resourceValues(forKeys: [
        .volumeTotalCapacityKey, .volumeAvailableCapacityKey,
      ]), let total = values.volumeTotalCapacity, let free = values.volumeAvailableCapacity,
      total > 0
    {
      data.capacity = Double(total)
      data.free = Double(free)
      data.disk = Int((100 * (1 - data.free / data.capacity)).rounded())
    }
    if let cpu = data.cpu {
      data.history.append((Double(cpu), Double(data.pressure ?? 0), data.rate))
      if data.history.count > 60 { data.history.removeFirst() }
    }
    if visible && now - lastScan >= 1.85 { scan(now) }
    tick += 1
    publish()
  }
  private func scan(_ now: Double) {
    let count = buffer.withUnsafeMutableBufferPointer { tasks($0.baseAddress, Int32($0.count)) }
    var current = [Int32: TaskSample](minimumCapacity: Int(count))
    var cpu = [Entry]()
    var ram = [Entry]()
    let elapsed = now - lastScan
    for r in buffer.prefix(Int(count)) {
      current[r.pid] = r
      ram.append(Entry(pid: r.pid, value: Double(r.footprint)))
      if let old = previous[r.pid], old.started == r.started, r.cpu >= old.cpu, elapsed > 0 {
        cpu.append(Entry(pid: r.pid, value: Double(r.cpu - old.cpu) * nanos / 1e7 / elapsed))
      }
    }
    data.scanned = lastScan > 0
    previous = current
    lastScan = now
    data.processors = topProcesses(cpu)
    data.memory = topProcesses(ram)
  }
}
