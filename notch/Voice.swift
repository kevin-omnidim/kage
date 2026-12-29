import AVFoundation

let VOICES = ["michael", "jane", "marius", "alba", "george", "vera", "charles", "eve", "paul", "mary", "peter_yearsley", "caro_davy"]
let INDIAN = ["arjun", "kabir", "meera"]
enum Bell { case sent, back, low, urgent }

@MainActor final class Voice: ObservableObject {
  @Published private(set) var speaking = false
  @Published private(set) var problem: String?
  @Published private(set) var now: Part?
  private(set) var ready = false
  var started: () -> Void = {}
  private let engine = AVAudioEngine(), mouth = AVAudioPlayerNode(), bell = AVAudioPlayerNode()
  private let sound = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 24000, channels: 1, interleaved: false)!
  private var turn = 0, simpleTurn = -1, open = false, parts: [Part] = [], names: [String] = [], waiting: [Int] = [], left = 0, actor: Process?, script: FileHandle?, quick: Process?, leash: FileHandle?, port = 0, rest: Task<Void, Never>?, kept: [(key: String, data: Data)] = [], given: Set<String> = [], coming: [String] = [], comingTurn = 1_000_000_000, base = 0, made: [Int: Data] = [:], whole: Set<Int> = [], due = 0
  private let simple = Kage.env["KAGE_VOICE_BIN"] ?? Bundle.main.bundlePath + "/Contents/Resources/pocket-tts"
  private let python = Kage.env["KAGE_ACTOR"] ?? Kage.home + "/Library/Application Support/Kage Notch/voice/bin/python"
  private let acting = Kage.env["KAGE_ACTOR_SCRIPT"] ?? Bundle.main.bundlePath + "/Contents/Resources/voice.py"
  var acts: Bool { FileManager.default.isExecutableFile(atPath: python) && FileManager.default.fileExists(atPath: acting) }
  var voices: [String] { acts ? VOICES + INDIAN : VOICES }

  init() {
    for node in [mouth, bell] { engine.attach(node); engine.connect(node, to: engine.mainMixerNode, format: sound) }
    if Kage.env["KAGE_NOTCH_SILENT"] != nil { engine.mainMixerNode.outputVolume = 0 }
  }

  func voice(of id: String, look: Int) -> String {
    if let mine = UserDefaults.standard.string(forKey: "voice-\(id)"), voices.contains(mine) { return mine }
    return VOICES[look % VOICES.count]
  }
  func choose(_ voice: String, for id: String) { UserDefaults.standard.set(voice, forKey: "voice-\(id)") }

  func ring(_ b: Bell) {
    let notes: [(Double, Double)] = switch b {
    case .sent: [(880, 0)]
    case .back: [(659.3, 0), (987.8, 0.13)]
    case .low: [(329.6, 0)]
    case .urgent: [(440, 0), (440, 0.2)]
    }
    let made = buffer(Int(24000 * (notes.last!.1 + (b == .sent ? 0.12 : 0.6)))), fade = b == .sent ? 45.0 : 9.0, loud = b == .sent ? 0.05 : 0.11
    for i in 0..<Int(made.frameLength) {
      var sum = 0.0
      for (pitch, from) in notes {
        let s = Double(i) / 24000 - from, wave = 2 * Double.pi * pitch * s
        if s > 0 { sum += (sin(wave) + 0.25 * sin(2 * wave)) * exp(-s * fade) * min(1, s * 250) * loud }
      }
      made.floatChannelData![0][i] = Float(sum)
    }
    guard (try? engine.start()) != nil else { return }
    bell.scheduleBuffer(made, completionCallbackType: .dataPlayedBack) { _ in DispatchQueue.main.async { MainActor.assumeIsolated { if !self.speaking { self.engine.pause() } } } }
    bell.play()
  }

  func warm(_ voice: String, _ tone: String = "good") { ready = !acts || memoryIsShort(); if start() { ask([["voice": voice, "text": "", "tone": tone]]) } }

  func say(_ what: [Part], quick: Bool = false, voice: (String) -> String) {
    stop()
    parts = what; names = what.map { voice($0.who) }; left = what.count
    if parts.isEmpty || !begin() { return }
    let have = Array(zip(names, parts).map { stored($0, $1) }.prefix { $0 != nil })
    for (i, data) in have.enumerated() { play(i, data!) }
    base = have.count
    if base == parts.count { return }
    if base == 0 ? !quick && start() : actor?.isRunning == true { ask(zip(names, parts).dropFirst(base).map { wish($0, $1) }) } else { simply(base) }
  }

  func prepare(_ what: [Part], voice: (String) -> String) {
    let missing = what.map { (voice($0.who), $0) }.filter { stored($0, $1) == nil && !given.contains(key($0, $1)) }
    if missing.isEmpty || !coming.isEmpty { return }
    coming = missing.map { key($0, $1) }; comingTurn += 1
    if start() { return send(comingTurn, missing.map { wish($0, $1) }) }
    warmQuick()
    let at = port
    Task {
      for (name, part) in missing {
        var sound = Data()
        let good = await spokenBy(at, simpleName(name), withoutTags(part.text)) { piece in await MainActor.run { sound.append(piece) } }
        if good { keep(key(name, part), sound) } else { given.insert(key(name, part)) }
      }
      coming = []
    }
  }
  func has(_ what: [Part], voice: (String) -> String) -> Bool { what.allSatisfy { stored(voice($0.who), $0) != nil } }
  private func key(_ name: String, _ part: Part) -> String { [name, part.tone, part.text].joined(separator: "\n") }
  private func wish(_ name: String, _ part: Part) -> [String: String] { ["voice": name, "text": part.text, "tone": part.tone] }
  private func stored(_ name: String, _ part: Part) -> Data? { let k = key(name, part); return kept.first { $0.key == k }?.data }
  private func keep(_ k: String, _ data: Data) { kept = kept.filter { $0.key != k }.suffix(59) + [(k, data)] }
  private func simpleName(_ name: String) -> String { VOICES.contains(name) ? name : name == "meera" ? "jane" : "michael" }
  private func came(_ i: Int, _ data: Data) {
    guard coming.indices.contains(i) else { return }
    if data.isEmpty { given.insert(coming[i]) } else { keep(coming[i], data) }
    if i == coming.count - 1 { coming = [] }
  }

  private func begin() -> Bool {
    problem = nil; speaking = true
    do { try engine.start() } catch { problem = "No sound: \(error.localizedDescription)"; speaking = false; return false }
    mouth.play()
    return true
  }
  func openMouth() { stop(); open = begin() }
  func add(_ part: Part, voice: String) {
    if !open { return }
    parts.append(part); names.append(voice); left += 1
    simpleTurn = turn
    make(parts.count - 1)
  }
  func closeMouth() { open = false; if waiting.isEmpty, left == 0 { stop() } }

  func stop() {
    turn += 1
    open = false; made = [:]; whole = []; due = 0
    speaking = false; now = nil; parts = []; waiting = []
    mouth.stop()
    engine.pause()
  }
  func quit() { stop(); engine.stop(); try? script?.close(); actor?.terminate(); letGo() }
  private func letGo() { try? leash?.close(); leash = nil; quick = nil }

  private func ask(_ parts: [[String: String]]) { coming = []; send(turn, parts) }
  private func send(_ turn: Int, _ parts: [[String: String]]) {
    guard var line = try? JSONSerialization.data(withJSONObject: ["turn": turn, "parts": parts]) else { return }
    line.append(10)
    do { try script?.write(contentsOf: line) } catch { gone() }
  }

  private func start() -> Bool {
    if actor?.isRunning == true { return true }
    if !acts || memoryIsShort() { return false }
    let p = Process(), into = Pipe(), out = Pipe()
    p.executableURL = URL(fileURLWithPath: python)
    p.arguments = ["-I", acting]
    p.standardInput = into; p.standardOutput = out; p.standardError = FileHandle.nullDevice
    _ = fcntl(into.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
    guard (try? p.run()) != nil else { return false }
    actor = p; script = into.fileHandleForWriting
    let from = out.fileHandleForReading
    DispatchQueue.global(qos: .userInitiated).async {
      func exactly(_ n: Int) -> Data? { var d = Data(); while d.count < n { guard let more = try? from.read(upToCount: n - d.count), !more.isEmpty else { return nil }; d.append(more) }; return d }
      while let head = exactly(12) {
        let n = head.withUnsafeBytes { raw in (0..<3).map { raw.loadUnaligned(fromByteOffset: $0 * 4, as: UInt32.self) } }
        guard let data = n[2] == .max ? Data() : exactly(Int(n[2])) else { break }
        DispatchQueue.main.async { MainActor.assumeIsolated { if n[2] == 0 { self.ready = true } else if Int(n[0]) == self.comingTurn { self.came(Int(n[1]), data) } else if Int(n[0]) == self.turn, self.simpleTurn != self.turn { let i = self.base + Int(n[1]); if data.isEmpty { self.simply(i) } else { self.keep(self.key(self.names[i], self.parts[i]), data); self.play(i, data) } } } }
      }
      DispatchQueue.main.async { MainActor.assumeIsolated { if self.actor === p { self.gone() } } }
    }
    return true
  }
  private func gone() {
    actor = nil; script = nil; ready = true
    given.formUnion(coming); coming = []
    if speaking, left > 0, simpleTurn != turn { simply(parts.count - left) }
  }

  private func simply(_ i: Int) {
    simpleTurn = turn
    due = i
    for k in i..<parts.count { make(k) }
  }

  func warmQuick() {
    rest?.cancel()
    rest = Task { try? await Task.sleep(for: .seconds(180)); if !Task.isCancelled { if speaking { warmQuick() } else { letGo() } } }
    if quick?.isRunning == true { return }
    port = freePort()
    let p = Process()
    let alive = Pipe()
    p.executableURL = URL(fileURLWithPath: "/bin/sh")
    p.arguments = ["-c", "exec 3<&0; \"$0\" \"$@\" </dev/null 3<&- & p=$!; (cat <&3 >/dev/null; kill $p) & wait $p", simple, "serve", "--host", "127.0.0.1", "--port", "\(port)", "--default-voice", "michael"]
    p.standardInput = alive; p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
    if (try? p.run()) != nil { quick = p; leash = alive.fileHandleForWriting }
  }

  private func make(_ i: Int) {
    warmQuick()
    let mine = turn, name = names[i], text = withoutTags(parts[i].text), at = port
    Task {
      let good = await spokenBy(at, simpleName(name), text) { piece in await MainActor.run { if self.turn == mine { self.arrived(i, piece, last: false) } } }
      guard turn == mine else { return }
      if good { arrived(i, Data(), last: true) } else { stop(); problem = "The voice did not start. Run notch/install.sh again." }
    }
  }

  private func arrived(_ i: Int, _ piece: Data, last: Bool) {
    made[i, default: Data()].append(piece)
    if last { whole.insert(i) }
    while let ready = made[due], whole.contains(due) || ready.count >= 9600 {
      let i = due, over = whole.contains(i)
      made[i] = over ? nil : Data()
      if over { due += 1 }
      play(i, ready, last: over)
      if !over { break }
    }
  }

  private func buffer(_ frames: Int) -> AVAudioPCMBuffer {
    let b = AVAudioPCMBuffer(pcmFormat: sound, frameCapacity: AVAudioFrameCount(frames))!
    b.frameLength = AVAudioFrameCount(frames)
    return b
  }

  private func play(_ i: Int, _ data: Data, last: Bool = true) {
    let count = data.count / 2, tail = last ? 2400 : 0, mine = turn
    if waiting.last != i {
      waiting.append(i)
      if waiting.count == 1 { now = parts[i]; started() }
    }
    if last { left -= 1 }
    if count + tail == 0 { return }
    let piece = buffer(count + tail)
    data.withUnsafeBytes { raw in for f in 0..<count { piece.floatChannelData![0][f] = Float(Int16(littleEndian: raw.loadUnaligned(fromByteOffset: f * 2, as: Int16.self))) / 32768 } }
    for f in count..<count + tail { piece.floatChannelData![0][f] = 0 }
    mouth.scheduleBuffer(piece, completionCallbackType: .dataPlayedBack) { _ in
      DispatchQueue.main.async { MainActor.assumeIsolated {
        guard self.turn == mine, last else { return }
        self.waiting.removeFirst()
        if let next = self.waiting.first { self.now = self.parts[next]; self.started() } else if self.left == 0, !self.open { self.stop() } else { self.now = nil }
      } }
    }
  }
}

func freePort() -> Int {
  let s = socket(AF_INET, SOCK_STREAM, 0)
  defer { close(s) }
  var at = sockaddr_in(), size = socklen_t(MemoryLayout<sockaddr_in>.size)
  at.sin_family = sa_family_t(AF_INET); at.sin_addr.s_addr = inet_addr("127.0.0.1")
  _ = withUnsafeMutablePointer(to: &at) { p in p.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(s, $0, size) == 0 ? getsockname(s, $0, &size) : -1 } }
  return Int(UInt16(bigEndian: at.sin_port))
}

struct Trim {
  private var held = Data(), begun = false
  mutating func add(_ piece: Data) -> Data? {
    let loud = piece.withUnsafeBytes { raw in stride(from: 0, to: raw.count - 1, by: 2).contains { abs(Int(Int16(littleEndian: raw.loadUnaligned(fromByteOffset: $0, as: Int16.self)))) > 100 } }
    if !loud { held = begun ? held + piece : piece; return nil }
    defer { held = Data(); begun = true }
    return held + piece
  }
  func end() -> Data { begun ? Data(held.prefix(5760)) : Data() }
}

func checkTrim() {
  let quiet = Data(count: 1920), loud = Data((0..<960).flatMap { _ in [UInt8(0), UInt8(8)] })
  var t = Trim()
  precondition(t.add(quiet) == nil && t.add(quiet) == nil && t.add(loud) == quiet + loud, "silence before the first word")
  precondition(t.add(quiet) == nil && t.add(loud) == quiet + loud, "a pause inside stays")
  for _ in 0..<9 { precondition(t.add(quiet) == nil) }
  precondition(t.end().count == 5760 && Trim().end().isEmpty, "a short pause after the last word")
}

func spokenBy(_ port: Int, _ voice: String, _ text: String, _ piece: @Sendable (Data) async -> Void) async -> Bool {
  let mark = UUID().uuidString
  var ask = URLRequest(url: URL(string: "http://127.0.0.1:\(port)/tts")!, timeoutInterval: 15)
  ask.httpMethod = "POST"
  ask.setValue("multipart/form-data; boundary=\(mark)", forHTTPHeaderField: "Content-Type")
  ask.httpBody = Data([("text", text), ("voice_url", voice)].map { "--\(mark)\r\nContent-Disposition: form-data; name=\"\($0)\"\r\n\r\n\($1)\r\n" }.joined().appending("--\(mark)--\r\n").utf8)
  for _ in 0..<150 {
    do {
      let (bytes, back) = try await URLSession.shared.bytes(for: ask)
      guard (back as? HTTPURLResponse)?.statusCode == 200 else { return false }
      var some = Data(), seen = 0, trim = Trim()
      for try await b in bytes {
        seen += 1
        if seen <= 44 { continue }
        some.append(b)
        if some.count == 1920 { if let heard = trim.add(some) { await piece(heard) }; some = Data() }
      }
      if some.count % 2 == 1 { some.removeLast() }
      if let heard = trim.add(some) { await piece(heard) }
      await piece(trim.end())
      return seen > 44
    } catch let e as URLError where e.code == .cannotConnectToHost { try? await Task.sleep(for: .milliseconds(100)) } catch { return false }
  }
  return false
}

func memoryIsShort() -> Bool {
  var level = Int32(1), size = MemoryLayout<Int32>.size
  return sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0 && level >= 4
}
