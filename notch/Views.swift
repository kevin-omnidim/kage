import SwiftUI

private let dim = Color.white.opacity(0.55), amber = hex(0xE5C07B), blue = hex(0x9DB8F0)

private struct Hanging: Shape {
  var radius: CGFloat
  var animatableData: CGFloat { get { radius } set { radius = newValue } }
  func path(in r: CGRect) -> Path { UnevenRoundedRectangle(bottomLeadingRadius: radius, bottomTrailingRadius: radius, style: .continuous).path(in: r) }
}

struct NotchView: View {
  @ObservedObject var n: Notch
  var body: some View {
    ZStack(alignment: .top) {
      Hanging(radius: n.mode == .card ? 24 : [.peek, .sent, .say, .listen].contains(n.mode) ? 18 : 10).fill(.black)
      if n.mode != .hidden {
        VStack(spacing: 0) {
          wings.frame(height: n.notch.height)
          if n.mode == .peek { peek.transition(.opacity) }
          if n.mode == .sent { sent.transition(.opacity) }
          if n.mode == .say { Saying(n: n, voice: n.voice).transition(.opacity) }
          if n.mode == .listen { Heard(n: n, ear: n.ear).transition(.opacity) }
          if n.mode == .card { CardView(n: n, voice: n.voice).transition(.opacity) }
        }
      }
    }
    .frame(width: n.size.width, height: n.size.height, alignment: .top)
    .clipShape(Hanging(radius: n.mode == .card ? 24 : [.peek, .sent, .say, .listen].contains(n.mode) ? 18 : 10))
    .contentShape(Rectangle())
    .onTapGesture { n.clicked() }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    .preferredColorScheme(.dark)
  }

  @ViewBuilder private var wings: some View {
    if n.mode != .card {
      HStack {
        Talking(n: n, voice: n.voice).frame(width: 42)
        Spacer()
        if n.mode == .listen { Bars(ear: n.ear).frame(width: 42) } else if n.mode == .sent { Dots().frame(width: 42) } else if n.mode == .wait { Waited(since: n.asked ?? 0).frame(width: 42) } else if n.mode == .say { Color.clear.frame(width: 42, height: 1) } else if n.nudge != nil { Image(systemName: "play.fill").font(.system(size: 10, weight: .bold)).foregroundStyle(.black).frame(width: 26, height: 18).background(blue, in: Capsule()).frame(width: 42) } else { Text(n.chat?.waiting == true ? "!" : "\(max(n.unread, 1))").font(.system(size: 11, weight: .bold)).foregroundStyle(.black)
          .frame(minWidth: 18, minHeight: 18).background(n.chat?.waiting == true ? amber : blue, in: Capsule()).frame(width: 42) }
      }
      .accessibilityElement(children: .ignore).accessibilityLabel(n.mode == .listen ? "Listening for \(n.title(n.shown))" : [.sent, .wait].contains(n.mode) ? "\(n.title(n.shown)) is thinking" : "\(n.title(n.shown)) has something for you\(n.nudge == nil ? "" : ", tap to hear it")").accessibilityAddTraits(.isButton)
    } else { Color.clear }
  }

  private var sent: some View {
    HStack(spacing: 8) {
      Text("You").fontWeight(.semibold)
      Text(n.topic ?? "").foregroundStyle(.white.opacity(0.75)).lineLimit(1)
      Spacer(minLength: 0)
    }
    .font(.system(size: 13)).padding(.horizontal, 18).frame(height: 40)
  }

  private var peek: some View {
    HStack(alignment: .firstTextBaseline, spacing: 8) {
      Text(n.title(n.shown)).fontWeight(.semibold)
      Text(n.nudge ?? (n.chat?.waiting == true ? "needs your yes" : plain(n.chat?.news ?? ""))).foregroundStyle(n.nudge == nil && n.chat?.waiting == true ? amber : .white.opacity(0.75)).lineLimit(n.nudge == nil ? 1 : 3)
      Spacer(minLength: 0)
      if n.nudge != nil { Text("Tap to hear").font(.system(size: 11, weight: .medium)).foregroundStyle(blue).fixedSize() }
    }
    .font(.system(size: 13)).padding(.horizontal, 18).frame(height: n.nudge == nil ? 40 : 74)
  }
}

private struct Talking: View {
  let n: Notch
  @ObservedObject var voice: Voice
  var body: some View { Face(look: n.look(voice.now?.who ?? n.shown), size: 22, talking: voice.now != nil) }
}

private struct Waited: View {
  let since: Double
  var body: some View {
    TimelineView(.periodic(from: .now, by: 1)) { t in
      let s = max(0, Int(t.date.timeIntervalSince1970 - since / 1000))
      if s < 10 { Dots() } else { Text(String(format: "%d:%02d", s / 60, s % 60)).font(.system(size: 11, weight: .medium)).monospacedDigit().foregroundStyle(dim) }
    }
  }
}

private struct Saying: View {
  @ObservedObject var n: Notch
  @ObservedObject var voice: Voice
  private let last = State(initialValue: "")
  private var who: String { n.title(voice.now?.who ?? n.shown) }
  private var about: String { [n.topic, n.asked.map { ago(Date().timeIntervalSince1970 - $0 / 1000) }].compactMap { $0 }.joined(separator: " · ") }
  var body: some View {
    VStack(alignment: .leading, spacing: 5) {
      HStack(spacing: 6) {
        Text(who).fontWeight(.semibold).foregroundStyle(["bad", "urgent"].contains(n.tone) ? amber : .white)
        Text(about).foregroundStyle(dim).lineLimit(1)
        Spacer(minLength: 0)
        if !voice.speaking { Text("Hold ⌃⌥ to answer").foregroundStyle(dim).fixedSize() }
      }
      .font(.system(size: 11))
      Text(voice.problem ?? (n.answering.isEmpty ? last.wrappedValue : n.answering)).font(.system(size: 14)).foregroundStyle(voice.problem == nil ? .white.opacity(0.95) : amber).lineLimit(n.answering.isEmpty ? 3 : 6).contentTransition(.opacity)
      Spacer(minLength: 0)
    }
    .padding(.horizontal, 20).padding(.top, 8).frame(height: n.size.height - n.notch.height).frame(maxWidth: .infinity, alignment: .leading)
    .onChange(of: voice.now, initial: true) { _, now in if let now { withAnimation(.easeOut(duration: 0.2)) { last.wrappedValue = withoutTags(now.text) } } }
    .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton)
  }
}

private struct Heard: View {
  @ObservedObject var n: Notch
  @ObservedObject var ear: Ear
  var body: some View {
    HStack(spacing: 8) {
      Text(n.title(n.shown)).fontWeight(.semibold)
      Text(n.note ?? (!ear.heard.isEmpty ? ear.heard : ear.live ? (n.free ? "Listening. Say goodbye, or tap both keys twice, to end" : "Listening") : "Opening the microphone")).foregroundStyle(n.note != nil ? amber : ear.heard.isEmpty ? dim : .white.opacity(0.9)).lineLimit(1).truncationMode(.head)
      Spacer(minLength: 0)
    }
    .font(.system(size: 13)).padding(.horizontal, 18).frame(height: 40)
  }
}

private struct Bars: View {
  @ObservedObject var ear: Ear
  var body: some View {
    HStack(spacing: 3) {
      ForEach(0..<4) { i in Capsule().fill(.white).frame(width: 3, height: 4 + 13 * ear.level * [0.6, 1, 0.8, 0.5][i]) }
    }
    .frame(height: 18).animation(.easeOut(duration: 0.1), value: ear.level)
  }
}

private struct Dots: View {
  var body: some View {
    TimelineView(.periodic(from: .now, by: 0.35)) { t in
      HStack(spacing: 4) { ForEach(0..<3) { i in Circle().fill(.white.opacity(Int(t.date.timeIntervalSinceReferenceDate / 0.35) % 3 == i ? 0.95 : 0.35)).frame(width: 5, height: 5) } }
    }
  }
}

private struct CardView: View {
  @ObservedObject var n: Notch
  @ObservedObject var voice: Voice
  private var card: Card? { n.page?.card.flatMap { $0.id == n.answered ? nil : $0 } }
  private var status: String {
    if card != nil { return "Needs your yes" }
    if n.page == nil { return "Opening" }
    return n.page?.state == "working" || n.sending != nil ? n.page?.doing ?? "Thinking" : voice.speaking ? "Speaking" : "Here"
  }

  var body: some View {
    VStack(spacing: 0) {
      header.frame(height: 56)
      ScrollViewReader { to in
        ScrollView {
          VStack(alignment: .leading, spacing: 12) {
            if let problem = n.problem ?? voice.problem { Text(problem).foregroundStyle(amber) }
            if n.page == nil, let news = n.chat?.news { Text(plain(news)).foregroundStyle(.white.opacity(0.75)) }
            ForEach(Array(n.lines.enumerated()), id: \.offset) { _, l in LineView(line: l, who: l.by == "bot" || l.by == "you" ? nil : n.title(l.by)) }
            if let card { approval(card) }
            Color.clear.frame(height: 1).id("end")
          }
          .font(.system(size: 13)).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20).padding(.vertical, 4)
          .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { h in withAnimation(.easeOut(duration: 0.2)) { n.bodyHeight = min(max(h, 40), 340) } }
        }
        .onChange(of: n.lines.count) { old, _ in if old > 0 { withAnimation { to.scrollTo("end") } } }
      }
      .frame(height: n.bodyHeight)
      reply.frame(height: 66)
    }
  }

  private var header: some View {
    HStack(spacing: 10) {
      Face(look: n.look(voice.now?.who ?? n.shown), size: 34, talking: voice.now != nil)
      VStack(alignment: .leading, spacing: 1) {
        Text(n.title(voice.now?.who ?? n.shown)).font(.system(size: 14, weight: .semibold))
        Text(status).font(.system(size: 11)).foregroundStyle(card == nil ? dim : amber).lineLimit(1)
      }
      Spacer()
      ForEach(n.pending.filter { $0.id != n.shown }.prefix(4)) { c in
        Button { n.open(c.id) } label: { Face(look: n.look(c.id), size: 22) }.buttonStyle(.plain).help(c.title).accessibilityLabel("Open \(c.title)")
      }
      icon(voice.speaking ? "stop.fill" : "speaker.wave.2.fill", voice.speaking ? "Stop speaking" : "Say it") { n.speak() }
      if FileManager.default.isExecutableFile(atPath: Kage.herdr) { icon("arrow.up.left.and.arrow.down.right", "Open the whole chat in Herdr") { n.openInHerdr() } }
      icon("xmark", "Close") { n.close() }
    }
    .padding(.horizontal, 20)
  }

  private func icon(_ name: String, _ says: String, _ act: @escaping () -> Void) -> some View {
    Button(action: act) { Image(systemName: name).font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.8)).frame(width: 26, height: 26).contentShape(Rectangle()) }
      .buttonStyle(.plain).help(says).accessibilityLabel(says)
  }

  private func approval(_ card: Card) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(card.title).fontWeight(.semibold)
      if !card.preview.isEmpty { Text(card.preview).font(.system(size: 12, design: .monospaced)).foregroundStyle(.white.opacity(0.8)).textSelection(.enabled) }
      HStack(spacing: 8) {
        Button("Yes") { n.answer(card, yes: true) }.buttonStyle(Pill(fill: amber, ink: .black))
        Button("No") { n.answer(card, yes: false) }.buttonStyle(Pill(fill: .white.opacity(0.14), ink: .white))
      }
    }
    .padding(12).frame(maxWidth: .infinity, alignment: .leading).background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
  }

  private var reply: some View {
    HStack(spacing: 8) {
      TextField("Message \(n.title(n.shown))", text: Binding(get: { n.drafts[n.shown] ?? "" }, set: { n.drafts[n.shown] = $0 }))
        .textFieldStyle(.plain).font(.system(size: 13)).onSubmit { n.send() }
      Button { n.send() } label: { Image(systemName: "arrow.up").font(.system(size: 12, weight: .bold)).foregroundStyle(.black).frame(width: 24, height: 24).background(.white.opacity((n.drafts[n.shown] ?? "").isEmpty ? 0.25 : 0.95), in: Circle()) }
        .buttonStyle(.plain).accessibilityLabel("Send")
    }
    .padding(.leading, 14).padding(.trailing, 7).frame(height: 38).background(.white.opacity(0.09), in: Capsule()).padding(.horizontal, 16)
  }
}

private struct Pill: ButtonStyle {
  let fill: Color, ink: Color
  func makeBody(configuration c: Configuration) -> some View {
    c.label.font(.system(size: 12, weight: .semibold)).foregroundStyle(ink).padding(.horizontal, 16).frame(height: 26).background(fill.opacity(c.isPressed ? 0.7 : 1), in: Capsule())
  }
}

private struct LineView: View {
  let line: Line, who: String?
  var body: some View {
    if line.by == "you" {
      Text(ownWords(line.text)).padding(.horizontal, 12).padding(.vertical, 7).background(.white.opacity(0.13), in: RoundedRectangle(cornerRadius: 12)).frame(maxWidth: .infinity, alignment: .trailing)
    } else {
      VStack(alignment: .leading, spacing: 6) {
        if let who { Text(who).font(.system(size: 11, weight: .semibold)).foregroundStyle(dim) }
        ForEach(Array(blocks(line.text).enumerated()), id: \.offset) { _, b in block(b) }
      }
      .textSelection(.enabled)
    }
  }
  @ViewBuilder private func block(_ b: Block) -> some View {
    switch b.kind {
    case .heading: Text(rich(b.text)).fontWeight(.semibold)
    case .bullet: HStack(alignment: .firstTextBaseline, spacing: 7) { Text("•").foregroundStyle(dim); Text(rich(b.text)) }
    case .code: Text(b.text).font(.system(size: 12, design: .monospaced)).foregroundStyle(.white.opacity(0.8))
    case .row: Text(rich(b.text)).foregroundStyle(.white.opacity(0.8))
    case .text: Text(rich(b.text))
    }
  }
  private func rich(_ s: String) -> AttributedString {
    (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(s)
  }
}
