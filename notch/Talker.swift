import Foundation

struct Said: Decodable { let id: Int?; let say: String?; let lead: Bool?; let skip: Bool?; let done: Bool?; let work: String?; let nudge: String?; let wait: Double?; let page: String?; let bot: String? }

@MainActor final class Talker {
  var heard: (Said) -> Void = { _ in }
  private var brain: Process?, pipe: FileHandle?, id = 0
  private let node = Kage.env["KAGE_NODE"] ?? ["\(Kage.home)/.local/bin/node", "/opt/homebrew/bin/node", "/usr/local/bin/node"].first { FileManager.default.isExecutableFile(atPath: $0) }
  private let script = Kage.env["KAGE_TALK"] ?? Bundle.main.bundlePath + "/Contents/Resources/talk.ts"

  private func start() -> Bool {
    if brain?.isRunning == true { return true }
    guard let node, FileManager.default.fileExists(atPath: script) else { return false }
    let p = Process(), into = Pipe(), out = Pipe()
    p.executableURL = URL(fileURLWithPath: node)
    p.arguments = [script]
    p.environment = Kage.shell.merging(["KAGE_TALK_OWNER": ownerName()]) { $1 }
    p.standardInput = into; p.standardOutput = out; p.standardError = FileHandle.nullDevice
    _ = fcntl(into.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
    guard (try? p.run()) != nil else { return false }
    brain = p; pipe = into.fileHandleForWriting
    let from = out.fileHandleForReading
    DispatchQueue.global(qos: .userInitiated).async {
      var left = Data()
      while case let more = from.availableData, !more.isEmpty {
        left.append(more)
        while let end = left.firstIndex(of: 10) {
          let line = Data(left[left.startIndex..<end])
          left = Data(left[left.index(after: end)...])
          if let said = try? JSONDecoder().decode(Said.self, from: line) { DispatchQueue.main.async { MainActor.assumeIsolated { self.heard(said) } } }
        }
      }
    }
    return true
  }

  @discardableResult func tell(_ order: [String: Any]) -> Bool {
    guard start(), var line = try? JSONSerialization.data(withJSONObject: order) else { return false }
    line.append(10)
    do { try pipe?.write(contentsOf: line); return true } catch { brain = nil; return false }
  }
  func answer(_ text: String, cut: String, open: Bool) -> Int? { id += 1; return tell(["said": text, "id": id, "cut": cut, "open": open]) ? id : nil }
  func quit() { try? pipe?.close(); brain?.terminate() }
}

func ownerName() -> String { NSFullUserName().split(separator: " ").first.map(String.init) ?? "" }
