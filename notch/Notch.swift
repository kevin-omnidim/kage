import AppKit
import SwiftUI

enum Mode { case hidden, small, peek, listen, sent, wait, say, card }
let SPOKEN_MARK = "🎙"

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
  @Published private(set) var note: String?
  @Published private(set) var topic: String?
  @Published private(set) var tone = "plain"
  private(set) var asked: Double?
  let voice = Voice(), ear = Ear()
  var pointed: () -> Bool = { false }
  var notch = CGSize(width: 185, height: 32)
  private var from = 0.0, looks: [String: Int] = [:], follow: Task<Void, Never>?, fold: Task<Void, Never>?, gate: Task<Void, Never>?, missed: String?, unheard: Double?, again: (() -> Void)?, paused: Double?, take = 0, turns = 0, awaiting: Double?, said: String?, talkingTo = "", talkUntil = Date.distantPast

  var pending: [Chat] { chats.filter(\.pending).sorted { $0.waiting && !$1.waiting } }
  var chat: Chat? { chats.first { $0.id == shown } }
  var unread: Int { pending.reduce(0) { $0 + ($1.unread ?? 0) } }
  var lines: [Line] { (page?.lines ?? []).filter { $0.at >= from && $0.by != "wake" } + (sending.map { [$0] } ?? []) }
  var size: CGSize {
    switch mode {
    case .hidden: notch
    case .small, .wait: CGSize(width: notch.width + 84, height: notch.height)
    case .peek, .sent: CGSize(width: max(notch.width + 84, 400), height: notch.height + 44)
    case .listen: CGSize(width: max(notch.width + 84, 440), height: notch.height + 44)
    case .say: CGSize(width: max(notch.width + 84, 460), height: notch.height + 86)
    case .card: CGSize(width: 480, height: notch.height + 122 + bodyHeight)
    }
  }
  func look(_ id: String) -> Int { looks[id] ?? chats.firstIndex { $0.id == id } ?? 0 }
  func voiceOf(_ id: String) -> String { voice.voice(of: id, look: look(id)) }
  func pick(_ name: String, for id: String) { voice.choose(name, for: id); voice.say([Part(who: id, text: "Hi \(owner), it's \(title(id))! This is how I sound when it all worked.", tone: "good")]) { _ in name } }
  var owner: String { NSFullUserName().split(separator: " ").first.map(String.init) ?? "" }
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
    if [.card, .listen, .sent, .wait, .say].contains(mode) || gate != nil || unheard != nil { missed = fresh?.id ?? missed; return }
    if let fresh, fresh.id == talkingTo, !fresh.waiting, Date() < talkUntil { return bring(fresh.id) }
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
    drop(); voice.stop()
    let unread = chats.first { $0.id == id }?.unread ?? 1
    shown = id; page = nil; problem = nil; sending = nil; answered = nil; awaiting = nil; heardIt(); topic = nil; from = 0; bodyHeight = 60
    move(.card)
    read(id, unread: unread, aloud: aloud)
  }

  private func read(_ id: String, unread: Int, aloud: Bool) {
    follow = Task {
      while !Task.isCancelled {
        do {
          let next = try await Kage.view(id, since: page?.rev)
          if Task.isCancelled { return }
          if page == nil, awaiting == nil {
            from = withQuestion(next.lines, next.lines.filter { $0.by != "you" && $0.by != "wake" }.suffix(max(1, min(unread, 5))).first?.at ?? 0)
            page = next
            if aloud { speak() }
          } else if next.rev != page?.rev { page = next }
          if let mine = sending, next.lines.contains(where: { $0.by == "you" && $0.at >= mine.at - 5000 && $0.text.trimmingCharacters(in: .whitespacesAndNewlines) == mine.text }) { sending = nil }
          problem = nil
          if let asked = awaiting { hearBack(next, asked) }
        } catch {
          if Task.isCancelled { return }
          problem = error.localizedDescription
          try? await Task.sleep(for: .seconds(2))
        }
      }
    }
  }

  private func withQuestion(_ lines: [Line], _ at: Double) -> Double {
    guard let before = lines.last(where: { $0.at < at && $0.by != "wake" }), before.by == "you" else { return at }
    return before.at
  }

  private func heardIt() { unheard = nil; again = nil }
  private func drop() { follow?.cancel(); fold?.cancel(); gate?.cancel(); gate = nil }

  func close() {
    drop(); voice.stop(); awaiting = nil; heardIt()
    let next = missed.flatMap { id in pending.first { $0.id == id } }
    missed = nil
    if let next { return peek(next) }
    if let left = pending.first(where: { $0.id != shown }) { shown = left.id; move(.small) } else { move(.hidden) }
  }

  func clickedAway() { if mode == .card { if voice.speaking { move(.say) } else { close() } } }
  func clicked() { if mode == .say { move(.card) } else if [.small, .peek, .sent, .wait].contains(mode) { open(shown) } }

  func listen() {
    if ![.card, .say, .sent, .wait].contains(mode), unheard == nil { shown = chats.first { $0.name == "soul" }?.id ?? chats.first?.id ?? "" }
    if shown.isEmpty { return }
    if mode != .listen { paused = awaiting }
    drop(); voice.stop(); note = nil; awaiting = nil; take += 1
    move(.listen)
    voice.warm(voiceOf(shown))
    do { try ear.start(names: chats.map(\.title) + ["Kage"] + Kage.words()) } catch { tell(error.localizedDescription) }
  }

  func cancelListening() { ear.cancel(); if mode == .listen { giveUp() } }
  private func giveUp() {
    if let again { read(shown, unread: 0, aloud: false); move(.small); return again() }
    guard let paused else { return close() }
    awaiting = paused
    move(.wait)
    read(shown, unread: 0, aloud: false)
  }

  func stopListening() {
    if mode != .listen || note != nil { return ear.cancel() }
    let id = shown, mine = take
    Task {
      do {
        let text = try await ear.finish()
        if mode != .listen || take != mine { return }
        if text.isEmpty { return tell("I did not catch that.") }
        ask(id, text)
      } catch { if take == mine { tell(error.localizedDescription) } }
    }
  }

  private func tell(_ what: String) {
    note = what
    fold?.cancel()
    fold = Task { try? await Task.sleep(for: .seconds(4)); if !Task.isCancelled, mode == .listen { giveUp() } }
  }

  private func ask(_ id: String, _ text: String) {
    let now = Date().timeIntervalSince1970 * 1000
    page = nil; problem = nil; sending = nil; answered = nil; said = nil; bodyHeight = 60
    from = min(now - 5000, unheard ?? now); awaiting = now; asked = now; heardIt(); talkingTo = id; talkUntil = Date() + 1800; topic = text
    voice.ring(.sent)
    move(.sent)
    fold?.cancel()
    fold = Task { try? await Task.sleep(for: .seconds(4)); if !Task.isCancelled, mode == .sent { move(.wait) } }
    follow = Task {
      do { try await Kage.bot("say", id, "\(SPOKEN_MARK) \(text)") } catch {
        drafts[id] = text
        open(id, aloud: false)
        problem = error.localizedDescription
        return
      }
      if !Task.isCancelled { read(id, unread: 0, aloud: false) }
    }
  }

  private func hearBack(_ page: Page, _ asked: Double) {
    let mine = page.lines.last { $0.by == "you" && $0.at >= asked - 5000 }, since = mine?.at ?? asked, now = Date().timeIntervalSince1970 * 1000
    let back = page.lines.last { $0.by != "you" && $0.by != "wake" && $0.at >= since }
    self.page = page
    if page.card == nil, page.state != "idle" || back == nil {
      if let back, back.say == nil, said == nil, now - asked < LATE * 1000, !microphoneInUse() { said = back.text; voice.say([Part(who: shown, text: spoken(back.text))], voice: voiceOf) }
      if page.state == "idle", now - asked > 90_000 { awaiting = nil; if [.sent, .wait].contains(mode) { close() } }
      return
    }
    awaiting = nil
    talkUntil = Date() + 1800
    if page.card == nil, let back, back.say == nil, back.text == said { move(.card); return closeAfterSpeech() }
    deliver(back, mine, asked)
  }

  private func bring(_ id: String) {
    shown = id
    gate = Task {
      var next = try? await Kage.view(id, since: nil)
      for _ in 0..<10 where next?.state == "working" && !Task.isCancelled { try? await Task.sleep(for: .milliseconds(500)); next = (try? await Kage.view(id, since: nil)) ?? next }
      if Task.isCancelled { return }
      guard let next, let line = next.lines.last(where: { $0.by != "you" && $0.by != "wake" }) else { gate = nil; if let c = chat { peek(c) }; return }
      let question = next.lines.last { $0.by == "you" && $0.at < line.at }
      page = next; problem = nil; sending = nil; answered = nil; bodyHeight = 60; asked = question?.at
      read(id, unread: 0, aloud: false)
      from = line.say == nil ? line.at : min(line.at, question?.at ?? line.at)
      deliver(line, line.say == nil ? nil : question, line.say == nil ? nil : question?.at, back: true)
    }
  }

  private func deliver(_ line: Line?, _ question: Line?, _ asked: Double?, back: Bool = false) {
    let id = shown, says = page?.card != nil ? [] : line.map { heard($0, bot: id) } ?? [], first = says.first
    let waited = asked.map { Date().timeIntervalSince1970 - $0 / 1000 }, late = back || waited.map { $0 > LATE } ?? true
    tone = page?.card != nil ? "bad" : first?.tone ?? "plain"
    topic = first?.topic ?? question.map { briefly($0.text) }
    unheard = line?.at ?? asked
    again = { [weak self] in self?.deliver(line, question, asked, back: back) }
    voice.warm(voiceOf(first?.who ?? id), tone)
    fold?.cancel(); gate?.cancel()
    gate = Task {
      let began = Date()
      var away = false
      while true {
        let any = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!), typed = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown)
        let now = moment(late: late, urgent: tone == "urgent", call: microphoneInUse(), idle: any, typed: typed, waited: Date().timeIntervalSince(began), away: away)
        if now == .now { break }
        if now == .away { away = true }
        if late { if mode != .small { move(.small) } } else if mode != .card { move(.card) }
        try? await Task.sleep(for: .milliseconds(400))
        if Task.isCancelled { return }
      }
      gate = nil
      var parts: [Part] = []
      if let card = page?.card { parts = [Part(who: id, text: "\(owner.isEmpty ? "" : "\(owner), ")I need your yes on something."), Part(who: id, text: spoken(card.title))] } else if late, let first {
        let speaker = first.who ?? id
        parts = [Part(who: speaker, text: spoken(opener(Return(owner: owner, bot: title(speaker), tone: first.tone, topic: first.topic, question: question.map { briefly($0.text) }, waited: waited.map { _ in Date().timeIntervalSince1970 - asked! / 1000 }, away: away, other: speaker != id, turn: turns))), tone: first.tone)]
        turns += 1
      }
      parts += says.flatMap { a in sentences(a.text).map { Part(who: a.who ?? id, text: $0, tone: a.tone) } }
      if parts.isEmpty { if let newer = page?.lines.last(where: { $0.by != "you" && $0.by != "wake" }) { deliver(newer, question, asked, back: back) } else { close() }; return }
      voice.say(parts, voice: voiceOf)
      if late || page?.card != nil { voice.ring(tone == "urgent" ? .urgent : tone == "bad" ? .low : .back) }
      move(late && page?.card == nil ? .say : .card)
      closeAfterSpeech()
    }
  }

  private func closeAfterSpeech() {
    let id = shown
    fold?.cancel()
    fold = Task {
      var quiet = 0
      while quiet < 10, !Task.isCancelled {
        try? await Task.sleep(for: .seconds(1))
        let left = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!) > 30
        if voice.speaking, let again, microphoneInUse() { voice.stop(); return again() }
        if !voice.speaking, !left { heardIt() }
        let busy = voice.speaking || left || page == nil || page?.card != nil || pointed() || !(drafts[id] ?? "").isEmpty || sending != nil || page?.state != "idle"
        quiet = busy ? 0 : quiet + 1
      }
      if !Task.isCancelled, [.card, .say].contains(mode), shown == id { close() }
    }
  }

  func speak() {
    if voice.speaking { return voice.stop() }
    let id = shown
    if let card = page?.card { return voice.say([Part(who: id, text: "I need your yes. \(spoken(card.title))")], voice: voiceOf) }
    guard let last = page?.lines.last(where: { $0.by != "you" && $0.by != "wake" }) else { return }
    voice.say(heard(last, bot: id).flatMap { a in sentences(a.text).map { Part(who: a.who ?? id, text: $0, tone: a.tone) } }, voice: voiceOf)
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
