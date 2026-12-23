import Foundation

private let speller: NumberFormatter = { let f = NumberFormatter(); f.numberStyle = .spellOut; f.locale = Locale(identifier: "en_US"); return f }()
private let months = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
private let NUMBER = "\\d[\\d,]*(?:\\.\\d+)?"

private func spell(_ s: String) -> String {
  let bare = s.replacingOccurrences(of: ",", with: "")
  let whole = bare.split(separator: ".")[0]
  if !s.contains(","), whole.count > 6 || (whole.count > 1 && whole.hasPrefix("0") && !bare.contains(".")) { return bare.map { $0 == "." ? "point" : speller.string(from: NSNumber(value: Int(String($0))!))! }.joined(separator: " ") }
  return speller.string(from: NSDecimalNumber(string: bare)) ?? s
}

private func swap(_ s: String, _ pattern: String, _ with: ([String]) -> String?) -> String {
  let found = try! NSRegularExpression(pattern: pattern).matches(in: s, range: NSRange(s.startIndex..., in: s))
  var out = s
  for m in found.reversed() {
    let parts = (0..<m.numberOfRanges).map { Range(m.range(at: $0), in: s).map { String(s[$0]) } ?? "" }
    if let word = with(parts) { out.replaceSubrange(Range(m.range, in: out)!, with: word) }
  }
  return out
}

func numbersInWords(_ text: String) -> String {
  let scale = ["k": " thousand", "K": " thousand", "M": " million", "L": " lakh", "Cr": " crore"]
  let units = ["ms": "milliseconds", "s": "seconds", "min": "minutes", "h": "hours", "GB": "gigabytes", "MB": "megabytes"]
  let digits = String(text.map { c in c.isASCII ? c : c.wholeNumberValue.flatMap { $0 < 10 ? Character(String($0)) : nil } ?? c })
  var s = swap(digits, "\\b(\\d{4})-(\\d{2})-(\\d{2})\\b") { p in
    guard let m = Int(p[2]), (1...12).contains(m) else { return nil }
    return "\(spell(String(Int(p[3])!))) \(months[m - 1])"
  }
  s = swap(s, "\\b([01]?\\d|2[0-3]):([0-5]\\d)(?::[0-5]\\d)?\\b(?:\\s*([AaPp][Mm])\\b)?") { p in
    let hour = Int(p[1])!, minute = Int(p[2])!, half = p[3].isEmpty ? (hour < 12 ? "AM" : "PM") : p[3].uppercased()
    return [spell(String((hour + 11) % 12 + 1)), minute == 0 ? "" : (minute < 10 ? "oh " : "") + spell(String(minute)), half].filter { !$0.isEmpty }.joined(separator: " ")
  }
  s = swap(s, "(₹|Rs\\.?|\\$|€|£)\\s?(\(NUMBER))(k|K|M|L|Cr)?\\b") { p in
    let coin = ["$": "dollars", "€": "euros", "£": "pounds"][p[1]] ?? "rupees"
    return "\(spell(p[2]))\(scale[p[3]] ?? "") \(coin)"
  }
  s = swap(s, "#(?=\\d)") { _ in "number " }
  s = swap(s, "(?<![\\w.])-(?=\\d)") { _ in "minus " }
  s = swap(s, "(?<=\\d)[–-](?=\\d)") { _ in " to " }
  s = swap(s, "(?<![\\w.])(\(NUMBER))(?:(%)|(k|K|M|L|Cr)\\b|\\s?(ms|s|min|h|GB|MB)\\b)?(?!\\w)") { p in
    spell(p[1]) + (p[2].isEmpty ? "" : " percent") + (scale[p[3]] ?? "") + (units[p[4]].map { " \($0)" } ?? "")
  }
  return s
}

func checkNumbers() {
  for (from, to) in [
    ("The balance is ₹4,250.", "The balance is four thousand two hundred fifty rupees."), ("$1.5k", "one point five thousand dollars"),
    ("PR #943 is 12.5% done", "PR number nine hundred forty-three is twelve point five percent done"), ("0.4 s, 15.6k calls", "zero point four seconds, fifteen point six thousand calls"),
    ("on 2026-12-22 at 18:05 IST", "on twenty-two December at six oh five PM IST"), ("14:00", "two PM"), ("at 9:30 am", "at nine thirty AM"),
    ("2-3 days", "two to three days"), ("id 270984123", "id two seven zero nine eight four one two three"), ("GPT-4o and v2", "GPT-4o and v2"), ("20 of 20.", "twenty of twenty."),
    ("call ९८७६५४३ at १८:०५", numbersInWords("call 9876543 at 18:05")),
  ] { let got = numbersInWords(from); precondition(got == to, "\(from) -> \(got)") }
}
