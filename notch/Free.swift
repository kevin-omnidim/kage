import Foundation

let HUSH = 0.9
let NOBODY = 12.0

/// Decides from the words so far and the loudness when someone who talks without holding the keys has finished.
struct Pause {
  private var words = "", changed: Double?, loud = 0.0, last: Double?
  let began: Double
  init(at: Double) { began = at }
  enum Now { case on, done, nobody }
  mutating func read(_ heard: String, level: Double, at: Double) -> Now {
    loud = max(level, loud * 0.995)
    if level > max(0.03, loud * 0.35) { last = at }
    if heard != words { words = heard; changed = at }
    guard let changed else { return at - began > NOBODY ? .nobody : .on }
    let still = at - changed
    return still >= 2.5 || still >= HUSH && at - (last ?? began) >= HUSH * 0.6 ? .done : .on
  }
}

func isGoodbye(_ said: String) -> Bool {
  let bare = said.lowercased().filter { $0.isLetter || $0 == " " || $0 == "'" }.trimmingCharacters(in: .whitespaces)
  return bare.replacingOccurrences(of: "  ", with: " ").range(of: "^((okay|ok|alright|thanks|thank you|great|cool) )*(good ?bye|bye|bye bye|that's all|that is all|stop listening|hang up|alvida)( (soul|now|for now|then|thanks))*$", options: .regularExpression) != nil
}

func checkFree() {
  var p = Pause(at: 0)
  precondition(p.read("", level: 0, at: 5) == .on && p.read("", level: 0, at: 12.1) == .nobody, "nobody spoke")
  p = Pause(at: 0)
  precondition(p.read("who", level: 0.5, at: 1) == .on && p.read("who is", level: 0.5, at: 1.5) == .on, "still talking")
  precondition(p.read("who is", level: 0.4, at: 2.5) == .on, "loud, so not done although no new word came")
  precondition(p.read("who is", level: 0.01, at: 2.8) == .on && p.read("who is", level: 0.01, at: 3.1) == .done, "quiet long enough")
  p = Pause(at: 0)
  precondition(p.read("hello", level: 0.5, at: 1) == .on && p.read("hello", level: 0.5, at: 3.6) == .done, "a loud room does not keep it open")
  precondition(isGoodbye("Okay, goodbye.") && isGoodbye("Bye Soul") && isGoodbye("Thanks, bye.") && isGoodbye("That's all.") && !isGoodbye("Say bye to Jo"))
}
