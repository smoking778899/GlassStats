import AppKit
import ServiceManagement

final class GlassDelegate: NSObject, NSApplicationDelegate {
  private var item: NSStatusItem!
  private let strip = Strip()
  private let board = Dashboard(frame: NSRect(origin: .zero, size: Dashboard.size))
  private var panel: NSPanel?
  private var monitors: [Any] = []
  private var latest = Snapshot()
  private lazy var sampler = Sampler { [weak self] data in
    guard let self else { return }
    latest = data
    strip.update(data)
    if panel?.isVisible == true { board.update(data) }
  }
  func applicationDidFinishLaunching(_ notification: Notification) {
    NSApp.setActivationPolicy(.accessory)
    MenuPlacement.prepare(in: .standard)
    item = NSStatusBar.system.statusItem(withLength: menuWidth(on: NSScreen.main))
    item.autosaveName = MenuPlacement.name
    item.isVisible = true
    guard let button = item.button else { return }
    strip.frame = button.bounds
    strip.autoresizingMask = [.width, .height]
    button.addSubview(strip)
    button.target = self
    button.action = #selector(clicked)
    button.sendAction(on: [.leftMouseUp, .rightMouseUp])
    button.toolTip = "GlassStats · CPU 占用 / 温度 / 内存压力 / 硬盘占用 / 网速 · 右键设置"
    let center = NSWorkspace.shared.notificationCenter
    for note in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification] {
      center.addObserver(self, selector: #selector(sleepNow), name: note, object: nil)
    }
    for note in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification] {
      center.addObserver(self, selector: #selector(wake), name: note, object: nil)
    }
    NotificationCenter.default.addObserver(
      self, selector: #selector(fit), name: NSApplication.didChangeScreenParametersNotification,
      object: nil)
    NotificationCenter.default.addObserver(
      self, selector: #selector(fit), name: NSWindow.didMoveNotification, object: button.window)
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self.fit() }
    sampler.start()
    if CommandLine.arguments.contains("--overview") {
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.show() }
    }
  }
  private func menuWidth(on screen: NSScreen?) -> CGFloat {
    let width = screen?.auxiliaryTopRightArea?.width ?? screen?.frame.width ?? 1024
    return MenuPlacement.width(
      rightArea: width, compact: UserDefaults.standard.bool(forKey: "compact"))
  }

  @objc private func fit() {
    guard let screen = item.button?.window?.screen else { return }
    let target = menuWidth(on: screen)
    if target != item.length {
      item.length = target
      strip.needsDisplay = true
    }
  }
  @objc private func compact() {
    let prefs = UserDefaults.standard
    prefs.set(!prefs.bool(forKey: "compact"), forKey: "compact")
    fit()
  }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    show()
    return true
  }
  @objc private func sleepNow() {
    hide()
    sampler.stop()
  }
  @objc private func wake() { sampler.start() }
  func applicationWillTerminate(_ notification: Notification) { sampler.stop() }
  @objc private func clicked() {
    if NSApp.currentEvent?.type == .rightMouseUp
      || NSApp.currentEvent?.modifierFlags.contains(.control) == true
    {
      hide()
      if let button = item.button { settings(button) }
    } else if panel?.isVisible == true {
      hide()
    } else {
      show()
    }
  }
  @objc private func settings(_ sender: NSButton) {
    let menu = NSMenu()
    menu.addItem(withTitle: "打开系统概览", action: #selector(show), keyEquivalent: "").target = self
    let layout = menu.addItem(withTitle: "紧凑菜单栏", action: #selector(compact), keyEquivalent: "")
    layout.target = self
    layout.state = UserDefaults.standard.bool(forKey: "compact") ? .on : .off
    let login = menu.addItem(
      withTitle: "登录时自动启动", action: #selector(toggleLogin), keyEquivalent: "")
    login.target = self
    switch SMAppService.mainApp.status {
    case .enabled: login.state = .on
    case .requiresApproval:
      login.title = "登录时自动启动（等待系统批准）"
      login.state = .mixed
    default: break
    }
    menu.addItem(withTitle: "打开系统登录项设置…", action: #selector(loginSettings), keyEquivalent: "")
      .target = self
    menu.addItem(.separator())
    menu.addItem(
      withTitle: "退出 GlassStats", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"
    ).target = NSApp
    menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.maxY + 3), in: sender)
  }
  @objc private func loginSettings() { SMAppService.openSystemSettingsLoginItems() }
  @objc private func toggleLogin() {
    let service = SMAppService.mainApp
    do {
      if service.status == .enabled {
        try service.unregister()
      } else {
        if service.status != .requiresApproval { try service.register() }
        if service.status == .requiresApproval { loginSettings() }
      }
    } catch { NSAlert(error: error).runModal() }
  }
  private func makePanel() -> NSPanel {
    let frame = board.bounds
    let p = NSPanel(
      contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
      defer: false)
    p.isOpaque = false
    p.backgroundColor = .clear
    p.hasShadow = true
    p.level = .popUpMenu
    p.hidesOnDeactivate = false
    p.isReleasedWhenClosed = false
    p.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient]
    let viewport = NSScrollView(frame: frame)
    viewport.drawsBackground = false
    viewport.hasVerticalScroller = true
    viewport.scrollerStyle = .overlay
    viewport.autohidesScrollers = true
    viewport.autoresizingMask = [.width, .height]
    viewport.documentView = board
    if #available(macOS 26, *) {
      let glass = NSGlassEffectView(frame: frame)
      glass.cornerRadius = Dashboard.outerRadius
      glass.contentView = viewport
      p.contentView = glass
    } else {
      let blur = NSVisualEffectView(frame: frame)
      blur.blendingMode = .behindWindow
      blur.material = .popover
      blur.state = .active
      blur.wantsLayer = true
      blur.layer?.cornerRadius = Dashboard.outerRadius
      blur.layer?.masksToBounds = true
      blur.addSubview(viewport)
      p.contentView = blur
    }
    let theme = NSButton(
      image: NSImage(
        systemSymbolName: "circle.lefthalf.filled", accessibilityDescription: "切换明暗外观")!,
      target: self, action: #selector(theme))
    theme.isBordered = false
    theme.frame = NSRect(x: Dashboard.inset + Dashboard.cardWidth - 37, y: 6, width: 30, height: 30)
    theme.toolTip = "切换明暗外观，按住 Option 点击跟随系统"
    board.addSubview(theme)
    let settings = NSButton(
      image: NSImage(systemSymbolName: "gearshape", accessibilityDescription: "设置")!, target: self,
      action: #selector(settings(_:)))
    settings.isBordered = false
    settings.frame = NSRect(x: theme.frame.minX - 29, y: 6, width: 30, height: 30)
    settings.toolTip = "菜单栏与登录项"
    board.addSubview(settings)
    if let saved = UserDefaults.standard.string(forKey: "appearance") {
      p.appearance = NSAppearance(named: NSAppearance.Name(saved))
    }
    return p
  }
  @objc private func theme() {
    guard let p = panel else { return }
    let dark = p.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    p.appearance =
      NSEvent.modifierFlags.contains(.option) ? nil : NSAppearance(named: dark ? .aqua : .darkAqua)
    UserDefaults.standard.set(p.appearance?.name.rawValue, forKey: "appearance")
    board.needsDisplay = true
  }
  @objc private func show() {
    guard panel?.isVisible != true, let button = item.button, let win = button.window,
      let screen = win.screen ?? NSScreen.main
    else { return }
    let p = panel ?? makePanel()
    panel = p
    let frame = screen.visibleFrame
    let anchor = win.convertToScreen(button.convert(button.bounds, to: nil))

    // Only shorter displays need to scroll. Always open at the CPU section.
    let available = min(anchor.minY, frame.maxY) - frame.minY - 10
    let height = min(Dashboard.size.height, max(1, floor(available)))
    p.setContentSize(NSSize(width: Dashboard.size.width, height: height))
    board.scroll(.zero)
    let x = max(
      frame.minX + 4, min(frame.maxX - p.frame.width - 4, anchor.midX - p.frame.width / 2))
    let y = max(frame.minY, min(anchor.minY, frame.maxY) - p.frame.height - 5)
    p.setFrameOrigin(NSPoint(x: x.rounded(), y: y.rounded()))
    board.update(latest)
    p.orderFrontRegardless()
    sampler.expand(true)
    let mask: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
    if let m = NSEvent.addGlobalMonitorForEvents(
      matching: mask, handler: { [weak self] _ in self?.hide() })
    {
      monitors.append(m)
    }
    if let m = NSEvent.addLocalMonitorForEvents(
      matching: mask.union(.keyDown),
      handler: { [weak self] e in
        if e.type == .keyDown {
          if e.keyCode == 53 {
            self?.hide()
            return nil
          }
        } else if e.window !== self?.panel && e.window !== self?.item.button?.window {
          self?.hide()
        }
        return e
      })
    {
      monitors.append(m)
    }
  }
  private func hide() {
    guard panel?.isVisible == true else { return }
    panel?.orderOut(nil)
    monitors.forEach { NSEvent.removeMonitor($0) }
    monitors.removeAll()
    sampler.expand(false)
    board.clear()
  }
}
let app = NSApplication.shared
let delegate = GlassDelegate()
app.delegate = delegate
app.run()
