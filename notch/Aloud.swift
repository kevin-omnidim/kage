import CoreGraphics
import Foundation

struct Aloud: Decodable, Equatable { var who: String?; var tone: String; var topic: String?; var text: String }
struct Part: Equatable { let who: String; let text: String; var tone = "plain" }

let LATE = 20.0
let AWAY = 120.0
let PAUSE = 2.0
let MOST_WAIT = 20.0

enum Moment { case now, wait, away }
func moment(late: Bool, urgent: Bool, call: Bool, idle: Double, typed: Double, waited: Double, away: Bool) -> Moment {
  if call { return .wait }
  if urgent || !late { return .now }
  if idle > AWAY { return .away }
  return typed >= PAUSE || (waited > MOST_WAIT && !away) ? .now : .wait
}

func ago(_ seconds: Double) -> String {
  let minutes = Int((seconds / 60).rounded())
  if minutes < 1 { return "a moment ago" }
  if minutes == 1 { return "a minute ago" }
  if minutes < 5 { return "a few minutes ago" }
  if minutes < 50 { return "about \(NumberFormatter.localizedString(from: NSNumber(value: Int((Double(minutes) / 5).rounded()) * 5), number: .spellOut)) minutes ago" }
  return minutes < 90 ? "about an hour ago" : "a while ago"
}

struct Return { let owner: String, bot: String, tone: String, topic: String?, question: String?, waited: Double?, away: Bool, other: Bool, turn: Int }
func opener(_ r: Return) -> String {
  let name = r.owner.isEmpty ? "" : " \(r.owner)", hey = r.owner.isEmpty ? "" : "\(r.owner), "
  let about = r.topic.map { "about \($0)" } ?? r.question.map { "about what you asked: \($0)" }
  func up(_ s: String) -> String { s.prefix(1).uppercased() + s.dropFirst() }
  if r.tone == "urgent" { return up("\(hey)sorry to break in, this can't wait.") + (about.map { " It's \($0)." } ?? "") }
  if r.tone == "bad" { return up("\(hey)\(r.other ? "it's \(r.bot), " : "")\(about.map { "it's \($0)" } ?? "I have some bad news").") }
  if r.away { return "Welcome back\(r.owner.isEmpty ? "" : ", \(r.owner)"). While you were away, I got you an answer\(about.map { " \($0)" } ?? "")." }
  if r.other { return "Hey\(name), it's \(r.bot)\(about.map { ", \($0)" } ?? "")." }
  guard let about, let waited = r.waited else { return "Hey\(name), it's \(r.bot). This just came in." }
  let asked = r.topic.map { "you asked me about \($0)" } ?? "you asked me: \(r.question ?? "")"
  switch r.turn % 3 {
  case 0: return "Hey\(name), I'm back! \(up(ago(waited))) \(asked)."
  case 1: return r.topic.map { up("\(hey)remember \($0)? I'm back with it.") } ?? "Hey\(name), I'm back \(about)."
  default: return "Hey\(name), I'm back \(about)."
  }
}

func heard(_ line: Line, bot: String) -> [Aloud] {
  if let say = line.say, !say.isEmpty { return say.prefix(4).map { var a = $0; a.text = spoken(a.text); return a } }
  return [Aloud(who: line.by == "bot" ? nil : line.by, tone: "plain", topic: nil, text: spoken(line.text))]
}

func isNews(_ news: String, _ text: String) -> Bool {
  let whole = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
  return news.count > 99 ? whole.hasPrefix(news.dropLast()) : whole == news
}

func briefly(_ question: String) -> String {
  let words = question.replacingOccurrences(of: SPOKEN_MARK, with: "").split(whereSeparator: \.isWhitespace)
  return words.prefix(12).joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: ".?!, ")) + (words.count > 12 ? " and so on" : "")
}

func sentences(_ text: String) -> [String] {
  var out: [String] = []
  text.enumerateSubstrings(in: text.startIndex..., options: .bySentences) { s, _, _, _ in
    guard let s = s?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return }
    if let last = out.last, last.count < 24 || s.count < 12 || withoutTags(last).isEmpty { out[out.count - 1] = "\(last) \(s)" } else { out.append(s) }
  }
  return out
}
func withoutTags(_ text: String) -> String { text.replacingOccurrences(of: "\\[\\w+\\]\\s*", with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces) }

func checkAloud() {
  precondition(isNews("All done.", "All\n done.") && !isNews("All done.", "All done. Next?") && isNews(String(repeating: "ab ", count: 46) + "a\u{fffd}", String(repeating: "ab\n", count: 60)))
  func at(_ late: Bool, _ urgent: Bool, _ call: Bool, _ idle: Double, _ typed: Double, _ waited: Double, _ away: Bool = false) -> Moment { moment(late: late, urgent: urgent, call: call, idle: idle, typed: typed, waited: waited, away: away) }
  precondition(at(false, false, false, 0, 0, 0) == .now && at(true, false, false, 0, 0.5, 3) == .wait && at(true, false, false, 0, 2.1, 3) == .now)
  precondition(at(true, false, false, 0, 0.5, 21) == .now && at(true, true, true, 0, 9, 99) == .wait && at(true, true, false, 0, 0.1, 0) == .now)
  precondition(at(true, false, false, 300, 300, 5) == .away && at(true, false, false, 0, 0.5, 400, true) == .wait)
  func say(_ tone: String = "good", topic: String? = "the big switch", question: String? = nil, waited: Double? = 200, away: Bool = false, other: Bool = false, turn: Int = 0) -> String {
    opener(Return(owner: "Ana", bot: "Dev", tone: tone, topic: topic, question: question, waited: waited, away: away, other: other, turn: turn))
  }
  precondition(say() == "Hey Ana, I'm back! A few minutes ago you asked me about the big switch.")
  precondition(say(turn: 1) == "Ana, remember the big switch? I'm back with it.")
  precondition(say("bad") == "Ana, it's about the big switch." && say("urgent") == "Ana, sorry to break in, this can't wait. It's about the big switch.")
  precondition(say(other: true) == "Hey Ana, it's Dev, about the big switch." && say(topic: nil, waited: nil) == "Hey Ana, it's Dev. This just came in.")
  precondition(say(away: true) == "Welcome back, Ana. While you were away, I got you an answer about the big switch.")
  precondition(say(topic: nil, question: "what are those") == "Hey Ana, I'm back! A few minutes ago you asked me: what are those.")
  precondition(ago(1200) == "about twenty minutes ago" && briefly("🎙 What are those?") == "What are those")
  precondition(sentences("Hey, I'm back! It is live now. Shall I turn it on for everyone?") == ["Hey, I'm back! It is live now.", "Shall I turn it on for everyone?"])
  precondition(withoutTags("[chuckle] It works. [sigh] Nearly.") == "It works. Nearly.")
  let line = try! JSONDecoder().decode(Line.self, from: Data(#"{"by":"bot","at":1,"text":"Long","say":[{"who":"forge","tone":"good","topic":"x","text":"[laugh] Paid ₹50."}]}"#.utf8))
  precondition(heard(line, bot: "soul")[0].who == "forge" && heard(line, bot: "soul")[0].text.hasPrefix("[laugh] Paid fifty"))
}
