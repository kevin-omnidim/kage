import SwiftUI

private let COLORS: [Color] = [0x6FB8A8, 0x8460F0, 0xD9539A, 0x4F7FF0, 0xE8A04A, 0x5DB86B].map { hex($0) }
func hex(_ n: Int) -> Color { Color(red: Double(n >> 16 & 255) / 255, green: Double(n >> 8 & 255) / 255, blue: Double(n & 255) / 255) }

private func turned(_ p: Path, _ degrees: Double, _ x: Double, _ y: Double) -> Path {
  p.applying(CGAffineTransform(translationX: x, y: y).rotated(by: degrees * .pi / 180).translatedBy(x: -x, y: -y))
}
private func disc(_ x: Double, _ y: Double, _ r: Double) -> Path { Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)) }

private struct Head: Shape {
  let look: Int
  func path(in rect: CGRect) -> Path {
    var p = Path()
    switch look % 4 {
    case 0: p = disc(50, 50, 46)
    case 1: p = turned(Path(roundedRect: CGRect(x: 13, y: 13, width: 74, height: 74), cornerRadius: 12), -14, 50, 50)
    case 2: for (x, y, r) in [(50, 50, 30), (54.7, 23.4, 19.5), (75.4, 40.8, 19.5), (70.7, 67.4, 19.5), (45.3, 76.6, 19.5), (24.6, 59.2, 19.5), (29.3, 32.6, 19.5)] { p.addPath(disc(x, y, r)) }
    default:
      p.move(to: CGPoint(x: 50, y: 4))
      p.addCurve(to: CGPoint(x: 92, y: 64), control1: CGPoint(x: 66, y: 4), control2: CGPoint(x: 92, y: 44))
      p.addCurve(to: CGPoint(x: 50, y: 96), control1: CGPoint(x: 92, y: 84), control2: CGPoint(x: 74, y: 96))
      p.addCurve(to: CGPoint(x: 8, y: 64), control1: CGPoint(x: 26, y: 96), control2: CGPoint(x: 8, y: 84))
      p.addCurve(to: CGPoint(x: 50, y: 4), control1: CGPoint(x: 8, y: 44), control2: CGPoint(x: 34, y: 4))
      p = turned(p, 10, 50, 50)
    }
    return p.applying(CGAffineTransform(scaleX: rect.width / 100, y: rect.height / 100))
  }
}
private struct Eyes: Shape {
  func path(in rect: CGRect) -> Path {
    var p = turned(Path(roundedRect: CGRect(x: 44, y: 32, width: 10, height: 24), cornerRadius: 5), -24, 49, 44)
    p.addPath(turned(Path(roundedRect: CGRect(x: 64, y: 28, width: 10, height: 24), cornerRadius: 5), -24, 69, 40))
    return p.applying(CGAffineTransform(scaleX: rect.width / 100, y: rect.height / 100))
  }
}

struct Face: View {
  let look: Int, size: CGFloat
  var talking = false
  private let shut = State(initialValue: false)
  private let lifted = State(initialValue: false)
  var body: some View {
    ZStack {
      Head(look: look).fill(COLORS[look % COLORS.count], style: FillStyle(eoFill: false))
      Eyes().fill(hex(0x141414)).scaleEffect(y: shut.wrappedValue ? 0.08 : 1, anchor: UnitPoint(x: 0.5, y: 0.42))
    }
    .frame(width: size, height: size)
    .scaleEffect(lifted.wrappedValue ? 1.06 : 1)
    .task { while !Task.isCancelled { try? await Task.sleep(for: .seconds(2.6)); await blink() } }
    .task(id: talking) {
      while talking, !Task.isCancelled { withAnimation(.easeInOut(duration: 0.28)) { lifted.wrappedValue.toggle() }; try? await Task.sleep(for: .seconds(0.28)) }
      withAnimation { lifted.wrappedValue = false }
    }
    .accessibilityHidden(true)
  }
  private func blink() async {
    withAnimation(.easeIn(duration: 0.08)) { shut.wrappedValue = true }
    try? await Task.sleep(for: .seconds(0.13))
    withAnimation(.easeOut(duration: 0.12)) { shut.wrappedValue = false }
  }
}
