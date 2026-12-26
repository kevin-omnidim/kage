import CoreGraphics
import Foundation

struct TalkKeys {
  enum Act: Equatable { case none, start, send, cancel, free }
  private var since: Double?, on = false, spoiled = false, typed: UInt32 = 0, tapped = -1.0

  mutating func read(_ flags: CGEventFlags, typed now: UInt32, at time: Double) -> Act {
    let all: CGEventFlags = [.maskControl, .maskAlternate, .maskCommand, .maskShift, .maskSecondaryFn], held = flags.intersection(all)
    if held == [.maskControl, .maskAlternate] {
      if spoiled { return .none }
      guard let since else { since = time; typed = now; return .none }
      if now != typed { return spoil() }
      if !on, time - since >= 0.15 { on = true; return .start }
      return .none
    }
    if !held.isSubset(of: [.maskControl, .maskAlternate]), since != nil { return spoil() }
    let was = on, brief = since.map { time - $0 < 0.3 } ?? false
    if held.isEmpty { spoiled = false } else if since != nil { spoiled = true }
    since = nil; on = false
    if !brief { return was ? .send : .none }
    let twice = time - tapped < 0.6
    tapped = twice ? -1 : time
    return twice ? .free : was ? .cancel : .none
  }
  private mutating func spoil() -> Act { let was = on; since = nil; on = false; spoiled = true; return was ? .cancel : .none }
}

func checkKeys() {
  let both: CGEventFlags = [.maskControl, .maskAlternate]
  func play(_ steps: [(CGEventFlags, UInt32, Double)]) -> [TalkKeys.Act] { var k = TalkKeys(); return steps.map { k.read($0.0, typed: $0.1, at: $0.2) }.filter { $0 != .none } }
  precondition(play([(.maskControl, 0, 0), (both, 0, 0.1), (both, 0, 0.3), (both, 0, 2), (.maskControl, 0, 2.1), ([], 0, 2.2)]) == [.start, .send])
  precondition(play([(both, 0, 0), (both, 1, 0.1), (both, 1, 0.5), ([], 1, 1)]) == [])
  precondition(play([(both, 0, 0), (both, 0, 0.2), (both, 1, 0.4), (both, 1, 1), ([], 1, 2), (both, 1, 3), (both, 1, 3.2)]) == [.start, .cancel, .start])
  precondition(play([(both, 0, 0), (both, 0, 0.2), (both.union(.maskCommand), 0, 0.4), ([], 0, 1)]) == [.start, .cancel])
  precondition(play([(both, 0, 0), ([], 0, 0.1)]) == [])
  precondition(play([(both, 0, 0), ([], 0, 0.1), (both, 0, 0.3), ([], 0, 0.4)]) == [.free])
  precondition(play([(both, 0, 0), ([], 0, 0.1), (both, 0, 2), ([], 0, 2.1)]) == [])
}
