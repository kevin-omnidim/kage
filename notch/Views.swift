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
      Hanging(radius: n.mode == .card ? 24 : n.mode == .peek ? 18 : 10).fill(.black)
      if n.mode != .hidden {
        VStack(spacing: 0) {
          wings.frame(height: n.notch.height)
          if n.mode == .peek { peek.transition(.opacity) }
          if n.mode == .card { CardView(n: n, voice: n.voice).transition(.opacity) }
        }
      }
    }
    .frame(width: n.size.width, height: n.size.height, alignment: .top)
    .clipShape(Hanging(radius: n.mode == .card ? 24 : n.mode == .peek ? 18 : 10))
    .contentShape(Rectangle())
    .onTapGesture { if n.mode == .small || n.mode == .peek { n.open(n.shown) } }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    .preferredColorScheme(.dark)
  }

  @ViewBuilder private var wings: some View {
    if n.mode != .card {
      HStack {
        Face(look: n.look(n.shown), size: 22).frame(width: 42)
        Spacer()
        Text(n.chat?.waiting == true ? "!" : "\(max(n.unread, 1))").font(.system(size: 11, weight: .bold)).foregroundStyle(.black)
          .frame(minWidth: 18, minHeight: 18).background(n.chat?.waiting == true ? amber : blue, in: Capsule()).frame(width: 42)
      }
      .accessibilityElement(children: .ignore).accessibilityLabel("\(n.title(n.shown)) has something for you").accessibilityAddTraits(.isButton)
    } else { Color.clear }
  }

  private var peek: some View {
    HStack(spacing: 8) {
      Text(n.title(n.shown)).fontWeight(.semibold)
      Text(n.chat?.waiting == true ? "needs your yes" : plain(n.chat?.news ?? "")).foregroundStyle(n.chat?.waiting == true ? amber : .white.opacity(0.75)).lineLimit(1)
      Spacer(minLength: 0)
    }
    .font(.system(size: 13)).padding(.horizontal, 18).frame(height: 40)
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
      Face(look: n.look(n.shown), size: 34, talking: voice.speaking)
      VStack(alignment: .leading, spacing: 1) {
        Text(n.title(n.shown)).font(.system(size: 14, weight: .semibold))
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
      Text(line.text).padding(.horizontal, 12).padding(.vertical, 7).background(.white.opacity(0.13), in: RoundedRectangle(cornerRadius: 12)).frame(maxWidth: .infinity, alignment: .trailing)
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
