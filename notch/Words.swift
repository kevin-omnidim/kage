import Foundation

let SPOKEN = 360

let HANDED = "\n\nJust before this, answered by your quick voice"
func ownWords(_ text: String) -> String { text.range(of: HANDED).map { String(text[..<$0.lowerBound]) } ?? text }

func shownName(_ name: String, _ about: String?) -> String {
  if let about, let cut = about.range(of: " (address: \(name))"), about.distance(from: about.startIndex, to: cut.lowerBound) <= 24 { return String(about[..<cut.lowerBound]) }
  return name.prefix(1).uppercased() + name.dropFirst()
}

struct Block: Equatable { enum Kind { case text, heading, bullet, row, code }; let kind: Kind; let text: String }

func blocks(_ text: String) -> [Block] {
  var out: [Block] = [], code = false
  for raw in text.components(separatedBy: "\n") {
    let line = raw.trimmingCharacters(in: .whitespaces)
    if line.hasPrefix("```") { code.toggle(); continue }
    if code { out.append(Block(kind: .code, text: raw)); continue }
    if line.isEmpty { continue }
    if line.hasPrefix("|") {
      if line.allSatisfy({ "|-: ".contains($0) }) { continue }
      let cells = line.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
      out.append(Block(kind: .row, text: cells.joined(separator: "  ·  ")))
    } else if let mark = line.range(of: "^#{1,6} +", options: .regularExpression) {
      out.append(Block(kind: .heading, text: String(line[mark.upperBound...])))
    } else if let mark = line.range(of: "^[-*•] +", options: .regularExpression) {
      out.append(Block(kind: .bullet, text: String(line[mark.upperBound...])))
    } else { out.append(Block(kind: .text, text: line)) }
  }
  return out
}

func plain(_ text: String) -> String {
  var s = text
  for (pattern, with) in [("!?\\[([^\\]]*)\\]\\([^)]*\\)", "$1"), ("https?://\\S+", "a link"), ("[*`]+", ""), ("(?<!\\w)_+|_+(?!\\w)", "")] {
    s = s.replacingOccurrences(of: pattern, with: with, options: .regularExpression)
  }
  return s.trimmingCharacters(in: .whitespacesAndNewlines)
}

func spoken(_ text: String) -> String {
  let said = blocks(text).filter { $0.kind != .code && $0.kind != .row }.map { numbersInWords(plain($0.text)) }.filter { !$0.isEmpty }
  let whole = said.map { ".!?:,;".contains($0.last!) ? $0 : "\($0)." }.joined(separator: " ")
  var short = "", more = false
  whole.enumerateSubstrings(in: whole.startIndex..., options: .bySentences) { sentence, _, _, stop in
    guard let sentence else { return }
    if !short.isEmpty, short.count + sentence.count > SPOKEN { more = true; stop = true; return }
    short += sentence
  }
  short = short.trimmingCharacters(in: .whitespaces)
  if short.isEmpty { return "I sent you something to look at." }
  return more ? "\(short) The rest is on the screen." : short
}

func checkWords() {
  precondition(shownName("atlas", "Customer (address: atlas). Tickets.") == "Customer")
  precondition(ownWords("🎙 Do it\(HANDED) from your notes:\n> x") == "🎙 Do it" && ownWords("Do it") == "Do it")
  precondition(shownName("soul", "The owner's own agent.") == "Soul")
  precondition(spoken("**Done.** See [the PR](https://x.y/1) and `a_b`") == "Done. See the PR and a_b.")
  precondition(spoken("Look:\n\n| a | b |\n|---|---|\n| 1 | 2 |\n\n```\nrm -rf\n```\n- one\n- two") == "Look: one. two.")
  precondition(spoken("```\ncode\n```") == "I sent you something to look at.")
  let long = spoken(String(repeating: "This is one sentence of the answer. ", count: 40))
  precondition(long.count < SPOKEN + 40 && long.hasSuffix("The rest is on the screen."))
  precondition(blocks("# Title\n- item\n| a | b |").map(\.kind) == [.heading, .bullet, .row])
  let bar = #"{"bots":[{"name":"scout","about":"x","state":"idle","news":"hi","unread":2}],"rooms":[{"name":"team","members":["scout"],"state":"waiting"}]}"#
  let read = try! JSONDecoder().decode(Bar.self, from: Data(bar.utf8))
  precondition(read.bots[0].pending && read.rooms[0].waiting && read.rooms[0].id == "#team")
  print("ok")
}
