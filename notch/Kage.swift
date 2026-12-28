import Foundation

struct Chat: Decodable, Equatable, Identifiable {
  let name: String
  let about: String?
  let state: String
  let news: String?
  let unread: Int?
  let members: [String]?
  var id: String { members == nil ? name : "#\(name)" }
  var waiting: Bool { state == "waiting" }
  var pending: Bool { waiting || news != nil }
  var title: String { members == nil ? shownName(name, about) : id }
}
struct Bar: Decodable { let bots: [Chat]; let rooms: [Chat] }

struct Line: Decodable, Equatable { let by: String; let text: String; let at: Double; var say: [Aloud]? = nil }
struct Card: Decodable, Equatable { let id: String; let title: String; let preview: String }
struct Page: Decodable { let rev: String; let lines: [Line]; let state: String; let doing: String?; let card: Card? }

struct Refused: LocalizedError { let errorDescription: String? }

enum Kage {
  static let home = FileManager.default.homeDirectoryForCurrentUser.path
  static let env = ProcessInfo.processInfo.environment
  static let dir = env["KAGE_DIR"] ?? "\(home)/.config/kage"
  static let command = env["KAGE_BIN"] ?? "\(home)/.local/bin/kage"
  static let shell = env.merging(["PATH": "\(home)/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"]) { $1 }
  static let herdr = "\(home)/.local/bin/herdr-app"

  static func chats() -> [Chat]? {
    guard let data = FileManager.default.contents(atPath: "\(dir)/bots/.bar.json"), let bar = try? JSONDecoder().decode(Bar.self, from: data) else { return nil }
    return bar.bots.sorted { $0.name == "soul" && $1.name != "soul" } + bar.rooms
  }

  static func lastLine(_ bot: String) -> Line? {
    guard let file = FileHandle(forReadingAtPath: "\(dir)/bots/\(bot)/chat.jsonl"), let end = try? file.seekToEnd() else { return nil }
    defer { try? file.close() }
    try? file.seek(toOffset: end > 100_000 ? end - 100_000 : 0)
    guard let tail = try? file.readToEnd() else { return nil }
    return tail.split(separator: 10).reversed().lazy.compactMap { try? JSONDecoder().decode(Line.self, from: Data($0)) }.first { $0.by != "you" && $0.by != "wake" }
  }

  static func words() -> [String] {
    ((try? String(contentsOfFile: "\(dir)/bots/words.txt", encoding: .utf8)) ?? "").split(separator: "\n").prefix(200).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
  }

  static func herdrLooks() -> [String: Int] {
    guard let data = FileManager.default.contents(atPath: "\(home)/.config/herdr-app/data/bot-bar/store.json"),
      let store = try? JSONDecoder().decode([String: String].self, from: data), let looks = store["looks"] else { return [:] }
    return (try? JSONDecoder().decode([String: Int].self, from: Data(looks.utf8))) ?? [:]
  }

  static func keepTime(_ ms: [String: Int]) {
    let path = "\(dir)/bots/.talk-times.jsonl"
    guard var line = try? JSONEncoder().encode(ms.merging(["at": Int(Date().timeIntervalSince1970)]) { $1 }) else { return }
    line.append(10)
    if !FileManager.default.fileExists(atPath: path) { FileManager.default.createFile(atPath: path, contents: nil) }
    guard let file = FileHandle(forWritingAtPath: path) else { return }
    defer { try? file.close() }
    _ = try? file.seekToEnd()
    try? file.write(contentsOf: line)
  }

  @discardableResult static func bot(_ args: String...) async throws -> Data { try await run(command, ["bot"] + args) }

  static func view(_ chat: String, since: String?) async throws -> Page {
    let args = ["bot", "view", chat] + (since.map { ["--since", $0] } ?? [])
    return try JSONDecoder().decode(Page.self, from: try await run(command, args))
  }

  @discardableResult static func run(_ program: String, _ args: [String]) async throws -> Data {
    try await withCheckedThrowingContinuation { done in
      DispatchQueue.global(qos: .userInitiated).async {
        let p = Process(), out = Pipe(), problems = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        FileManager.default.createFile(atPath: problems.path, contents: nil)
        defer { try? FileManager.default.removeItem(at: problems) }
        p.executableURL = URL(fileURLWithPath: program)
        p.arguments = args
        p.environment = shell
        p.standardOutput = out
        p.standardError = try? FileHandle(forWritingTo: problems)
        do { try p.run() } catch { return done.resume(throwing: error) }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        if p.terminationStatus == 0 { return done.resume(returning: data) }
        let why = (try? String(contentsOf: problems, encoding: .utf8))?.split(separator: "\n").last.map(String.init)
        done.resume(throwing: Refused(errorDescription: why ?? "Kage did not answer."))
      }
    }
  }
}
