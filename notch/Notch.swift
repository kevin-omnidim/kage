import AppKit
import Combine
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
  @Published private(set) var nudge: String?
  @Published private(set) var answering = ""
  let voice = Voice(), ear = Ear(), talker = Talker()
  var pointed: () -> Bool = { false }
  @Published private(set) var free = false
  var holding = false, script: [String] = [], scripted = false
  private var hands: Task<Void, Never>?, strangers = 0
  var notch = CGSize(width: 185, height: 32)
  private var from = 0.0, looks: [String: Int] = [:], follow: Task<Void, Never>?, fold: Task<Void, Never>?, gate: Task<Void, Never>?, missed: String?, unheard: Double?, again: (() -> Void)?, paused: Double?, take = 0, turns = 0, awaiting: Double?, said: String?, talkingTo = "", talkUntil = Date.distantPast
  private var quickly: Int?, talked: [(bot: String, line: Line)] = [], acked = false, leading = false, cut = "", partial: AnyCancellable?, clock: [String: Int] = [:], idle = 0.0, looked = Date.distantPast, nudgeEnds = Date.distantPast, nudgePage: String?

  init() {
    partial = ear.$heard.removeDuplicates().debounce(for: .milliseconds(250), scheduler: DispatchQueue.main).sink { [weak self] text in
      guard let self, mode == .listen, !text.isEmpty, chat?.members == nil else { return }
      talker.tell(["hear": text, "cut": cut, "open": free && !holding])
    }
    talker.heard = { [weak self] in self?.told($0) }
    voice.started = { [weak self] in self?.sounded() }
  }

  var pending: [Chat] { chats.filter(\.pending).sorted { $0.waiting && !$1.waiting } }
  var chat: Chat? { chats.first { $0.id == shown } }
  var unread: Int { pending.reduce(0) { $0 + ($1.unread ?? 0) } }
  var lines: [Line] { ((page?.lines ?? []) + talked.filter { $0.bot == shown }.map(\.line)).filter { $0.at >= from && $0.by != "wake" }.sorted { $0.at < $1.at } + (sending.map { [$0] } ?? []) }
  var size: CGSize {
    switch mode {
    case .hidden: notch
    case .small, .wait: CGSize(width: notch.width + 84, height: notch.height)
    case .peek, .sent: CGSize(width: max(notch.width + 84, nudge == nil ? 400 : 470), height: notch.height + (nudge == nil ? 44 : 78))
    case .listen: CGSize(width: max(notch.width + 84, 440), height: notch.height + 44)
    case .say: CGSize(width: max(notch.width + 84, 460), height: notch.height + max(86, 50 + 18 * CGFloat(min(6, answering.count / 56 + 1))))
    case .card: CGSize(width: 480, height: notch.height + 122 + bodyHeight)
    }
  }
  var seen: String { "\(mode) | \(title(shown)) | shows: \(nudge ?? chat?.news ?? "") | card: \(lines.map(\.text).joined(separator: " / ")) | says: \(voice.now?.text ?? "")" }
  func look(_ id: String) -> Int { looks[id] ?? chats.firstIndex { $0.id == id } ?? 0 }
  func voiceOf(_ id: String) -> String { voice.voice(of: id, look: look(id)) }
  func pick(_ name: String, for id: String) { voice.choose(name, for: id); voice.say([Part(who: id, text: "Hi \(owner), it's \(title(id))! This is how I sound when it all worked.", tone: "good")]) { _ in name } }
  var owner: String { ownerName() }
  func title(_ id: String) -> String { chats.first { $0.id == id }?.title ?? id }

  func tick() {
    lookUp()
    defer { readAhead() }
    guard let next = Kage.chats() else { return }
    if let held, held.ends > Date(), mode == .hidden, next.allSatisfy({ !$0.pending }) { self.held = nil; nudge = held.text; return bringUp(held.bot, ring: false) }
    if next == chats || pointed() && [.small, .peek].contains(mode) { return }
    let was = chats
    if Set(next.map(\.id)) != Set(was.map(\.id)) { looks = Kage.herdrLooks() }
    chats = next
    let fresh = next.first { c in
      let old = was.first { $0.id == c.id }
      return (c.waiting && old?.waiting != true) || (c.news != nil && (c.news != old?.news || c.unread != old?.unread))
    }
    if [.card, .listen, .sent, .wait, .say].contains(mode) || gate != nil || unheard != nil { missed = fresh?.id ?? missed; return }
    if let fresh, fresh.id == talkingTo, !fresh.waiting, Date() < talkUntil { return bring(fresh.id) }
    if let fresh { peek(fresh) } else if nudge != nil { return } else if pending.isEmpty { move(.hidden) } else if !pending.contains(where: { $0.id == shown }) { shown = pending[0].id }
  }

  private func move(_ to: Mode) { withAnimation(.spring(response: 0.38, dampingFraction: 0.82)) { mode = to } }

  private func peek(_ c: Chat) {
    hold()
    shown = c.id
    voice.warmQuick()
    move(.peek)
    fold?.cancel()
    fold = Task { try? await Task.sleep(for: .seconds(8)); if !Task.isCancelled, mode == .peek { move(.small) } }
  }

  func open(_ id: String, aloud: Bool = true) {
    passed(opened: true); drop(); voice.stop()
    let c = chats.first { $0.id == id }, line = aloud ? c.flatMap(newest) : nil
    subject = line?.at; tapped = aloud ? Date() : nil
    shown = id; page = nil; problem = nil; sending = nil; answered = nil; awaiting = nil; heardIt(); topic = nil; from = 0; bodyHeight = 60
    move(.card)
    if let line { voice.say(said(line, by: id), quick: true, voice: voiceOf) }
    read(id, unread: c?.unread ?? 1, news: c?.news, aloud: aloud)
  }

  private func read(_ id: String, unread: Int, news: String? = nil, keepFrom: Bool = false, aloud: Bool) {
    follow = Task {
      while !Task.isCancelled {
        do {
          let next = try await Kage.view(id, since: page?.rev)
          if Task.isCancelled { return }
          if page == nil, awaiting == nil {
            let about = Self.line(of: news, in: next.lines), begun = subject
            if !keepFrom { subject = begun ?? about?.at; from = withQuestion(next.lines, next.lines.filter { $0.by != "you" && $0.by != "wake" }.suffix(max(1, min(unread, 5))).map(\.at).min().map { min($0, about?.at ?? $0) } ?? 0) }
            page = next
            if aloud, next.card != nil || begun == nil { voice.stop(); speak() }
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
  private func drop() { tapped = nil; quickly = nil; talker.tell(["stop": true]); follow?.cancel(); fold?.cancel(); gate?.cancel(); gate = nil }

  func close() {
    free = false; hands?.cancel()
    drop(); voice.stop(); awaiting = nil; heardIt()
    let next = missed.flatMap { id in pending.first { $0.id == id } }
    missed = nil
    if let next { return peek(next) }
    if let left = pending.first(where: { $0.id != shown }) ?? (page == nil ? pending.first : nil) { shown = left.id; move(.small) } else { move(.hidden) }
  }

  func clickedAway() { if mode == .card { if voice.speaking { move(.say) } else { close() } } }
  private var tapped: Date?, ahead: [String: (news: String, line: Line)] = [:], subject: Double?, nudgeBot = "", held: (text: String, bot: String, ends: Date)?, arriving = false

  private func readAhead() {
    if voice.speaking || gate != nil || ![.hidden, .small, .peek].contains(mode) { return }
    if let nudge { return voice.prepare(nudgeParts(nudge, by: nudgeBot), voice: voiceOf) }
    ahead = ahead.filter { id, _ in pending.contains { $0.id == id } }
    for c in pending.prefix(3) { if let line = newest(c) { voice.prepare(said(line, by: c.id), voice: voiceOf) } }
  }
  private func newest(_ c: Chat) -> Line? {
    guard c.members == nil, !c.waiting, let news = c.news else { return nil }
    if let known = ahead[c.id], known.news == "\(c.unread ?? 0) \(news)" { return known.line }
    guard let line = Self.line(of: news, in: Kage.kept(c.name)) else { return nil }
    ahead[c.id] = ("\(c.unread ?? 0) \(news)", line)
    return line
  }
  private static func line(of news: String?, in lines: [Line]) -> Line? { news.flatMap { n in lines.last { $0.by != "you" && $0.by != "wake" && isNews(n, $0.text) } } }
  private func said(_ line: Line, by id: String) -> [Part] { heard(line, bot: id).flatMap { a in sentences(a.text).map { Part(who: a.who ?? id, text: $0, tone: a.tone) } } }
  private func nudgeParts(_ text: String, by id: String) -> [Part] { sentences(numbersInWords(text)).map { Part(who: id, text: $0) } }

  func clicked() { if nudge != nil, [.small, .peek].contains(mode) { sayNudge() } else if mode == .say { showChat() } else if [.small, .peek, .sent, .wait].contains(mode) { open(shown) } }

  private func showChat() {
    move(.card)
    if page != nil || quickly != nil || awaiting != nil { return }
    let c = chat
    read(shown, unread: c?.unread ?? 0, news: c?.news, keepFrom: c?.news == nil, aloud: false)
  }

  func listen(file: String? = nil) {
    if ![.card, .say, .sent, .wait].contains(mode), unheard == nil { shown = chats.first { $0.name == "soul" }?.id ?? chats.first?.id ?? "" }
    if shown.isEmpty { return }
    if mode != .listen { paused = awaiting }
    cut = voice.now?.text ?? ""
    passed(opened: true); drop(); voice.stop(); note = nil; awaiting = nil; take += 1
    move(.listen)
    voice.warmQuick()
    if chat?.members == nil { talker.tell(["warm": shown]) }
    do { try ear.start(names: chats.map(\.title) + ["Kage"] + Kage.words(), file: file) } catch { tell(error.localizedDescription) }
  }

  func talkFreely() {
    if free, mode != .wait { ear.cancel(); return close() }
    free = true; strangers = 0
    if mode != .listen { reopen() }
    hands?.cancel()
    hands = Task {
      var pause: Pause?, mine = -1, over = -1, done = 0
      while free, !Task.isCancelled {
        try? await Task.sleep(for: .milliseconds(100))
        let now = ProcessInfo.processInfo.systemUptime
        if mode == .listen, !holding {
          if note != nil { free = false; return }
          if !ear.live || over == take { continue }
          if mine != take { mine = take; pause = Pause(at: now) }
          switch pause?.read(ear.heard, level: ear.level, at: now) {
          case .done: over = take; finishListening()
          case .nobody:
            if paused == nil {
              let id = shown
              ear.cancel()
              if missed != id { return close() }
              free = false; missed = nil; move(.small)
              return bring(id)
            }
            cancelListening()
          default: break
          }
        } else if [.say, .card].contains(mode), !voice.speaking, quickly == nil, gate == nil, page?.card == nil, awaiting == nil || acked, (drafts[shown] ?? "").isEmpty {
          done += 1
          if done < 3 { continue }
          done = 0
          if microphoneInUse() { free = false; return }
          reopen()
        } else { done = 0 }
      }
    }
  }
  private func reopen() { if scripted, script.isEmpty { return close() }; listen(file: script.isEmpty ? nil : script.removeFirst()) }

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
    finishListening(byHand: true)
  }
  private func finishListening(byHand: Bool = false) {
    let id = shown, mine = take
    if ear.heard.contains(" "), chat?.members == nil { talker.tell(["hear": ear.heard, "cut": cut, "open": free && !byHand]) }
    Task {
      do {
        let text = try await ear.finish()
        if mode != .listen || take != mine { return }
        if free, isGoodbye(text) { return close() }
        if text.isEmpty { return tell("I did not catch that.") }
        ask(id, text, open: free && !byHand)
      } catch { if take == mine { tell(error.localizedDescription) } }
    }
  }

  private func tell(_ what: String) {
    note = what
    fold?.cancel()
    fold = Task { try? await Task.sleep(for: .seconds(4)); if !Task.isCancelled, mode == .listen { giveUp() } }
  }

  private func ask(_ id: String, _ text: String, open: Bool) {
    let now = Date().timeIntervalSince1970 * 1000
    page = nil; problem = nil; sending = nil; answered = nil; said = nil; bodyHeight = 60
    from = min(now - 5000, unheard ?? now); awaiting = now; asked = now; heardIt(); talkingTo = id; talkUntil = Date() + 1800; topic = text
    acked = false; answering = ""; leading = false; clock = ["words": since(ear.ended)]
    voice.ring(.sent)
    move(.sent)
    fold?.cancel()
    fold = Task { try? await Task.sleep(for: .seconds(4)); if !Task.isCancelled, mode == .sent { move(.wait) } }
    if chat?.members == nil, let turn = talker.answer(text, cut: cut, open: open) {
      quickly = turn
      follow = Task { try? await Task.sleep(for: .seconds(12)); if !Task.isCancelled, quickly == turn { quickly = nil; handOver(id, text, text) } }
    } else { handOver(id, text, text) }
  }

  private func handOver(_ id: String, _ text: String, _ whole: String) {
    follow?.cancel()
    follow = Task {
      do { try await Kage.bot("say", id, "\(SPOKEN_MARK) \(whole)") } catch {
        drafts[id] = text
        open(id, aloud: false)
        problem = error.localizedDescription
        return
      }
      if !Task.isCancelled { read(id, unread: 0, aloud: false) }
    }
  }

  private func since(_ then: Date) -> Int { Int(Date().timeIntervalSince(then) * 1000) }

  private func told(_ s: Said) {
    if let text = s.nudge, let bot = s.bot { return speakUp(bot, text, wait: s.wait ?? 1800, page: s.page) }
    guard let id = s.id, id == quickly else { return }
    if let text = s.say {
      if answering.isEmpty, !leading { voice.openMouth(); tone = "plain"; fold?.cancel(); move(.say) }
      if s.lead == true { leading = true } else {
        if answering.isEmpty { clock["thought"] = since(ear.ended) }
        answering += (answering.isEmpty ? "" : " ") + text
      }
      voice.add(Part(who: shown, text: numbersInWords(plain(text))), voice: voiceOf(shown))
    }
    guard s.done == true else { return }
    follow?.cancel(); quickly = nil
    if s.skip == true {
      awaiting = nil; strangers += 1
      return free && strangers < 3 ? reopen() : close()
    }
    strangers = 0
    let now = Date().timeIntervalSince1970 * 1000, text = topic ?? ""
    if answering.isEmpty { if leading { voice.closeMouth() }; return handOver(shown, text, s.work ?? text) }
    voice.closeMouth()
    talked = talked.suffix(20) + (s.work == nil ? [(shown, Line(by: "you", text: text, at: self.asked ?? now))] : []) + [(shown, Line(by: "bot", text: answering, at: s.work == nil ? now : now + 1500))]
    talkUntil = Date() + 1800
    if let work = s.work {
      acked = true
      handOver(shown, text, work)
      fold = Task {
        while voice.speaking, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(200)) }
        try? await Task.sleep(for: .seconds(1))
        if !Task.isCancelled, mode == .say, awaiting != nil { move(.wait) }
      }
    } else {
      awaiting = nil
      closeAfterSpeech()
    }
  }

  private func sounded() {
    if let tapped { Kage.keepTime(["play": since(tapped)]); return self.tapped = nil }
    guard clock["words"] != nil, clock["sound"] == nil else { return }
    if leading, clock["lead"] == nil { clock["lead"] = since(ear.ended); return }
    clock["sound"] = since(ear.ended)
    Kage.keepTime(clock)
  }

  private func lookUp() {
    let quiet = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!), back = idle > 1200 && quiet < 30
    if quiet > idle || back || quiet < 5 { idle = quiet }
    if nudge != nil, Date() > nudgeEnds { passed(opened: false); if [.small, .peek].contains(mode) { close() } }
    guard back || Date().timeIntervalSince(looked) > 60, quiet < 60, [.hidden, .small].contains(mode), gate == nil, !microphoneInUse(), let soul = chats.first(where: { $0.name == "soul" }) else { return }
    looked = Date()
    talker.tell(["check": soul.id, "back": back])
  }

  private func speakUp(_ bot: String, _ text: String, wait: Double, page: String?) {
    if arriving { return }
    arriving = true
    Task {
      defer { arriving = false }
      let began = Date(), parts = nudgeParts(text, by: bot)
      while Date().timeIntervalSince(began) < 15, !voice.has(parts, voice: voiceOf) || pointed() {
        if !voice.speaking { voice.prepare(parts, voice: voiceOf) }
        try? await Task.sleep(for: .milliseconds(250))
      }
      if gate != nil || microphoneInUse() || ![.hidden, .small].contains(mode) { return held = (text, bot, Date() + wait) }
      passed(opened: false); held = nil
      nudge = text; nudgeEnds = Date() + wait; nudgePage = page
      bringUp(bot, ring: true)
    }
  }
  private func hold() { if let nudge { held = (nudge, nudgeBot, nudgeEnds) }; nudge = nil }
  private func bringUp(_ bot: String, ring: Bool) {
    shown = bot; nudgeBot = bot
    voice.warmQuick()
    if ring { voice.ring(.back) }
    move(.peek)
    fold?.cancel()
    fold = Task { try? await Task.sleep(for: .seconds(15)); if !Task.isCancelled, mode == .peek, nudge != nil { move(.small) } }
  }

  private func passed(opened: Bool) {
    guard let text = nudge else { return }
    nudge = nil
    talker.tell(["check": nudgeBot, "nudged": text, "opened": opened])
  }

  private func sayNudge() {
    guard let text = nudge else { return }
    let id = nudgeBot, parts = nudgeParts(text, by: id)
    passed(opened: true)
    drop(); shown = id; tapped = Date(); page = nil; tone = "plain"; topic = nudgePage == nil ? "something I noticed" : "your morning"; asked = nil
    if let nudgePage { NSWorkspace.shared.open(URL(fileURLWithPath: nudgePage)) }
    from = Date().timeIntervalSince1970 * 1000
    talked = talked.suffix(20) + [(id, Line(by: "bot", text: text, at: from))]
    subject = from
    answering = text
    voice.say(parts, quick: true, voice: voiceOf)
    move(.say)
    closeAfterSpeech()
  }

  private func hearBack(_ page: Page, _ asked: Double) {
    let mine = page.lines.last { $0.by == "you" && $0.at >= asked - 5000 }, since = mine?.at ?? asked, now = Date().timeIntervalSince1970 * 1000
    let back = page.lines.last { $0.by != "you" && $0.by != "wake" && $0.at >= since }
    self.page = page
    if page.card == nil, page.state != "idle" || back == nil {
      if let back, !acked, back.say == nil, said == nil, now - asked < LATE * 1000, !microphoneInUse() { said = back.text; voice.say([Part(who: shown, text: spoken(back.text))], voice: voiceOf) }
      if page.state == "idle", now - asked > 90_000 { awaiting = nil; if [.sent, .wait, .say].contains(mode) { close() } }
      return
    }
    awaiting = nil
    talkUntil = Date() + 1800
    if page.card == nil, let back, back.say == nil, back.text == said { move(.card); return closeAfterSpeech() }
    if let back { talker.tell(["told": back.text]) }
    deliver(back, mine, asked)
  }

  private func bring(_ id: String) {
    hold()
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
    if late { voice.warm(voiceOf(first?.who ?? id), tone) } else { voice.warmQuick() }
    fold?.cancel(); gate?.cancel()
    gate = Task {
      let began = Date()
      var away = false
      while true {
        let any = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!), typed = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown)
        let now = moment(late: late, urgent: tone == "urgent", call: microphoneInUse(), idle: any, typed: typed, waited: Date().timeIntervalSince(began), away: away)
        let held = voice.speaking || late && !voice.ready && Date().timeIntervalSince(began) < 12
        if now == .now, !held { break }
        if now == .away { away = true }
        if voice.speaking {} else if late { if mode != .small { move(.small) } } else if mode != .card { move(.card) }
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
      answering = ""
      voice.say(parts, quick: !late, voice: voiceOf)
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
        let busy = voice.speaking || left || page?.card != nil || pointed() || !(drafts[id] ?? "").isEmpty || sending != nil || page.map { $0.state != "idle" } ?? (mode == .card)
        quiet = busy ? 0 : quiet + 1
      }
      if !Task.isCancelled, [.card, .say].contains(mode), shown == id { close() }
    }
  }

  func speak() {
    if voice.speaking { return voice.stop() }
    let id = shown
    if let card = page?.card { return voice.say([Part(who: id, text: "I need your yes. \(spoken(card.title))")], quick: true, voice: voiceOf) }
    let mine = lines.last { $0.by == "you" }?.at ?? 0
    guard let last = lines.first(where: { $0.at == subject && $0.at > mine }) ?? lines.last(where: { $0.by != "you" }) else { return }
    voice.say(said(last, by: id), quick: true, voice: voiceOf)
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
