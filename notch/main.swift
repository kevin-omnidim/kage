import AppKit
import Combine
import ServiceManagement
import SwiftUI

if CommandLine.arguments.contains("--check") { checkKeys(); checkNumbers(); checkTrim(); checkFree(); checkAloud(); checkWords(); exit(0) }

if CommandLine.arguments.contains("--voices") { print(VOICES.joined(separator: " ")); exit(0) }

final class Panel: NSPanel {
  override var canBecomeKey: Bool { true }
  override func constrainFrameRect(_ r: NSRect, to: NSScreen?) -> NSRect { r }
}
final class Host: NSHostingView<AnyView> { override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true } }

@MainActor final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
  let notch = Notch()
  let awake = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "watching for bot messages")
  let panel = Panel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
  var keys = TalkKeys()
  var watching: Set<AnyCancellable> = [], shrink: Task<Void, Never>?

  func applicationDidFinishLaunching(_: Notification) {
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = false
    panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    panel.becomesKeyOnlyIfNeeded = true
    panel.hidesOnDeactivate = false
    panel.isReleasedWhenClosed = false
    if Kage.env["KAGE_NOTCH_SHARED"] == nil { panel.sharingType = .none }
    let links = OpenURLAction { ["http", "https"].contains($0.scheme?.lowercased()) ? .systemAction : .discarded }
    let host = Host(rootView: AnyView(NotchView(n: notch).environment(\.openURL, links)))
    host.sizingOptions = []
    host.safeAreaRegions = []
    let menu = NSMenu()
    menu.delegate = self
    host.menu = menu
    panel.contentView = host
    NSApp.mainMenu = editMenu()
    notch.objectWillChange.sink { [weak self] in DispatchQueue.main.async { self?.place() } }.store(in: &watching)
    NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification).sink { [weak self] _ in self?.place() }.store(in: &watching)
    NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in self?.notch.clickedAway() }
    NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
      guard e.keyCode == 53, self?.notch.mode == .card else { return e }
      self?.notch.close()
      return nil
    }
    if !UserDefaults.standard.bool(forKey: "asked-login"), Kage.env["KAGE_DIR"] == nil {
      UserDefaults.standard.set(true, forKey: "asked-login")
      try? SMAppService.mainApp.register()
    }
    Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.notch.tick() } }
    Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.readKeys() } }
    notch.pointed = { [weak self] in self.map { $0.panel.frame.contains(NSEvent.mouseLocation) } ?? false }
    notch.tick()
    if let files = Kage.env["KAGE_NOTCH_HEAR"] { rehearse(files.split(separator: ":").map(String.init)) }
  }

  private func rehearse(_ files: [String]) {
    Task {
      for file in files {
        try? await Task.sleep(for: .seconds(Double(Kage.env["KAGE_NOTCH_GAP"] ?? "") ?? 9))
        if file == "tap" { tap(); continue }
        if file == "look" { print(notch.seen); fflush(stdout); continue }
        if file == "close" { notch.close(); continue }
        if file == "free" { notch.script = files.filter { $0 != "free" }; notch.scripted = true; notch.talkFreely(); return }
        if file == "mic" { notch.listen(); try? await Task.sleep(for: .seconds(6)); notch.stopListening(); continue }
        notch.listen(file: file)
        notch.stopListening()
      }
    }
  }

  private func tap() {
    let at = NSPoint(x: panel.frame.width / 2, y: 20)
    for kind in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
      if let e = NSEvent.mouseEvent(with: kind, location: at, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) { panel.sendEvent(e) }
    }
  }

  func readKeys() {
    let state = CGEventSourceStateID.combinedSessionState
    switch keys.read(CGEventSource.flagsState(state), typed: CGEventSource.counterForEventType(state, eventType: .keyDown), at: ProcessInfo.processInfo.systemUptime) {
    case .start: notch.holding = true; notch.listen()
    case .send: notch.holding = false; notch.stopListening()
    case .cancel: notch.holding = false; notch.cancelListening()
    case .free: notch.holding = false; notch.talkFreely()
    case .none: break
    }
  }

  func applicationShouldHandleReopen(_: NSApplication, hasVisibleWindows: Bool) -> Bool {
    if notch.mode != .card, let first = notch.pending.first ?? notch.chats.first { notch.open(first.id, aloud: first.pending) }
    return false
  }

  func place() {
    guard let screen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.screens.first else { return }
    let top = screen.safeAreaInsets.top, left = screen.auxiliaryTopLeftArea?.width ?? 0, right = screen.auxiliaryTopRightArea?.width ?? 0
    let size = top > 0 ? CGSize(width: screen.frame.width - left - right, height: top) : CGSize(width: 120, height: 28)
    if notch.notch != size { notch.notch = size }
    let want = notch.size, now = panel.frame.size, mid = top > 0 ? screen.frame.minX + left + size.width / 2 : screen.frame.midX
    func fit(_ s: CGSize) { panel.setFrame(NSRect(x: (mid - s.width / 2).rounded(), y: screen.frame.maxY - s.height, width: s.width, height: s.height), display: true) }
    shrink?.cancel()
    if notch.mode != .hidden {
      fit(CGSize(width: max(want.width, panel.isVisible ? now.width : 0), height: max(want.height, panel.isVisible ? now.height : 0)))
      panel.orderFrontRegardless()
    }
    shrink = Task {
      try? await Task.sleep(for: .milliseconds(450))
      if Task.isCancelled { return }
      if notch.mode == .hidden { panel.orderOut(nil) } else { fit(notch.size) }
    }
  }

  func menuNeedsUpdate(_ menu: NSMenu) {
    menu.removeAllItems()
    for c in notch.chats where c.members == nil {
      let item = menu.addItem(withTitle: "\(c.title)'s Voice", action: nil, keyEquivalent: ""), voices = NSMenu()
      for name in notch.voice.voices {
        let one = voices.addItem(withTitle: name.split(separator: "_").map(\.capitalized).joined(separator: " "), action: #selector(pickVoice), keyEquivalent: "")
        one.target = self
        one.representedObject = [c.id, name]
        one.state = notch.voiceOf(c.id) == name ? .on : .off
      }
      item.submenu = voices
    }
    menu.addItem(.separator())
    menu.addItem(withTitle: "Hold Control + Option to Talk", action: nil, keyEquivalent: "")
    menu.addItem(withTitle: "Tap Both Twice to Talk Hands-Free", action: nil, keyEquivalent: "")
    let login = menu.addItem(withTitle: "Open at Login", action: #selector(toggleLogin), keyEquivalent: "")
    login.target = self
    login.state = SMAppService.mainApp.status == .enabled ? .on : .off
    menu.addItem(withTitle: "Quit Kage Notch", action: #selector(NSApplication.terminate), keyEquivalent: "")
  }
  @objc func pickVoice(_ item: NSMenuItem) { if let p = item.representedObject as? [String] { notch.pick(p[1], for: p[0]) } }
  func applicationWillTerminate(_: Notification) { notch.voice.quit(); notch.talker.quit() }
  @objc func toggleLogin() {
    if SMAppService.mainApp.status == .enabled { try? SMAppService.mainApp.unregister() } else { try? SMAppService.mainApp.register() }
  }

  private func editMenu() -> NSMenu {
    let bar = NSMenu(), item = NSMenuItem(), edit = NSMenu(title: "Edit")
    for (title, act, key) in [("Undo", "undo:", "z"), ("Cut", "cut:", "x"), ("Copy", "copy:", "c"), ("Paste", "paste:", "v"), ("Select All", "selectAll:", "a")] { edit.addItem(withTitle: title, action: Selector(act), keyEquivalent: key) }
    item.submenu = edit
    bar.addItem(item)
    return bar
  }
}

MainActor.assumeIsolated {
  let delegate = App()
  NSApplication.shared.delegate = delegate
  NSApplication.shared.setActivationPolicy(.accessory)
  withExtendedLifetime(delegate) { NSApplication.shared.run() }
}
