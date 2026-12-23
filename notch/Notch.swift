import AppKit
import SwiftUI

enum Mode { case hidden, small, peek, card }

@MainActor final class Notch: ObservableObject {
  @Published private(set) var mode = Mode.hidden
  @Published private(set) var chats: [Chat] = []
  @Published private(set) var shown = ""
  @Published private(set) var page: Page?
  @Published private(set) var problem: String?
  @Published private(set) var sending: Line?
  @Published private(set) var answered: String?
  @Published private(set) var typing = 0
  @Published var drafts: [String: String] = [:]
  @Published var bodyHeight: CGFloat = 60
  let voice = Voice()
  var notch = CGSize(width: 185, height: 32)
  private var from = 0.0, looks: [String: Int] = [:], follow: Task<Void, Never>?, fold: Task<Void, Never>?, loaded = false

  var pending: [Chat] { chats.filter(\.pending).sorted { $0.waiting && !$1.waiting } }
  var chat: Chat? { chats.first { $0.id == shown } }
  var unread: Int { pending.reduce(0) { $0 + ($1.unread ?? 0) } }
  var lines: [Line] { (page?.lines ?? []).filter { $0.at >= from && $0.by != "wake" } + (sending.map { [$0] } ?? []) }
  var size: CGSize {
    switch mode {
    case .hidden: notch
    case .small: CGSize(width: notch.width + 84, height: notch.height)
    case .peek: CGSize(width: max(notch.width + 84, 400), height: notch.height + 44)
    case .card: CGSize(width: 480, height: notch.height + 122 + bodyHeight)
    }
  }
  func look(_ id: String) -> Int { looks[id] ?? chats.firstIndex { $0.id == id } ?? 0 }
  func voiceOf(_ id: String) -> String { voice.voice(of: id, look: look(id)) }
  func pick(_ name: String, for id: String) { voice.choose(name, for: id); voice.say("Hi, this is \(title(id)). I will sound like this.", as: name) }
  func title(_ id: String) -> String { chats.first { $0.id == id }?.title ?? id }

  func tick() {
    guard let next = Kage.chats() else { return }
    if next == chats { return }
    let was = chats
    if Set(next.map(\.id)) != Set(was.map(\.id)) { looks = Kage.herdrLooks() }
    chats = next
    let fresh = next.first { c in
      let old = was.first { $0.id == c.id }
      return (c.waiting && old?.waiting != true) || (c.news != nil && (c.news != old?.news || c.unread != old?.unread))
    }
    defer { loaded = true }
    if mode == .card { return }
    if let fresh { peek(fresh) } else if pending.isEmpty { move(.hidden) } else if !pending.contains(where: { $0.id == shown }) { shown = pending[0].id }
  }

  private func move(_ to: Mode) { withAnimation(.spring(response: 0.38, dampingFraction: 0.82)) { mode = to } }

  private func peek(_ c: Chat) {
    shown = c.id
    move(.peek)
    fold?.cancel()
    fold = Task { try? await Task.sleep(for: .seconds(8)); if !Task.isCancelled, mode == .peek { move(.small) } }
  }

  func open(_ id: String, aloud: Bool = true) {
    fold?.cancel(); follow?.cancel(); voice.stop()
    let unread = chats.first { $0.id == id }?.unread ?? 1
    shown = id; page = nil; problem = nil; sending = nil; answered = nil; from = 0; bodyHeight = 60
    move(.card)
    follow = Task {
      while !Task.isCancelled {
        do {
          let next = try await Kage.view(id, since: page?.rev)
          if Task.isCancelled { return }
          if page == nil {
            from = next.lines.filter { $0.by != "you" && $0.by != "wake" }.suffix(max(1, min(unread, 5))).first?.at ?? 0
            page = next
            if aloud { speak() }
          } else if next.rev != page?.rev { page = next }
          if let mine = sending, next.lines.contains(where: { $0.by == "you" && $0.at >= mine.at - 5000 && $0.text.trimmingCharacters(in: .whitespacesAndNewlines) == mine.text }) { sending = nil }
          problem = nil
        } catch {
          if Task.isCancelled { return }
          problem = error.localizedDescription
          try? await Task.sleep(for: .seconds(2))
        }
      }
    }
  }

  func close() {
    follow?.cancel(); voice.stop()
    let left = pending.filter { $0.id != shown }
    if let next = left.first { shown = next.id; move(.small) } else { move(.hidden) }
  }

  func speak() {
    if voice.speaking { return voice.stop() }
    if let card = page?.card { return voice.say("I need your yes. \(spoken(card.title))", as: voiceOf(shown)) }
    guard let last = page?.lines.last(where: { $0.by != "you" && $0.by != "wake" }) else { return }
    voice.say(spoken(last.text), as: voiceOf(last.by == "bot" ? shown : last.by))
  }

  func send() {
    let id = shown, text = (drafts[id] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    if text.isEmpty || sending != nil { return }
    drafts[id] = ""
    sending = Line(by: "you", text: text, at: Date().timeIntervalSince1970 * 1000)
    voice.stop()
    Task {
      do { try await Kage.bot("say", id, text) } catch {
        if (drafts[id] ?? "").isEmpty { drafts[id] = text }
        if shown == id { sending = nil; problem = error.localizedDescription }
      }
    }
  }

  func answer(_ card: Card, yes: Bool) {
    answered = card.id
    voice.stop()
    Task { do { try await Kage.bot("answer", card.id, yes ? "yes" : "no") } catch { answered = nil; problem = error.localizedDescription } }
  }

  func openInHerdr() {
    let id = shown
    close()
    Task {
      _ = try? await Kage.run(Kage.herdr, ["do", "bot-bar.open-\(id)"])
      NSWorkspace.shared.runningApplications.first { $0.localizedName == "Herdr" }?.activate()
    }
  }
}
