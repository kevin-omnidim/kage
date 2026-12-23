import AVFoundation

let VOICES = ["michael", "jane", "marius", "alba", "george", "vera", "charles", "eve", "paul", "mary", "peter_yearsley", "caro_davy"]
let INDIAN = ["arjun", "kabir", "meera"]
enum Bell { case sent, back, low, urgent }

@MainActor final class Voice: ObservableObject {
  @Published private(set) var speaking = false
  @Published private(set) var problem: String?
  @Published private(set) var now: Part?
  private let engine = AVAudioEngine(), mouth = AVAudioPlayerNode(), bell = AVAudioPlayerNode()
  private let sound = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 24000, channels: 1, interleaved: false)!
  private var turn = 0, simpleTurn = -1, parts: [Part] = [], names: [String] = [], waiting: [Part] = [], left = 0, actor: Process?, script: FileHandle?, plainOne: Process?
  private let simple = Kage.env["KAGE_VOICE_BIN"] ?? Bundle.main.bundlePath + "/Contents/Resources/pocket-tts"
  private let python = Kage.env["KAGE_ACTOR"] ?? Kage.home + "/Library/Application Support/Kage Notch/voice/bin/python"
  private let acting = Kage.env["KAGE_ACTOR_SCRIPT"] ?? Bundle.main.bundlePath + "/Contents/Resources/voice.py"
  var acts: Bool { FileManager.default.isExecutableFile(atPath: python) && FileManager.default.fileExists(atPath: acting) }
  var voices: [String] { acts ? VOICES + INDIAN : VOICES }

  init() {
    for node in [mouth, bell] { engine.attach(node); engine.connect(node, to: engine.mainMixerNode, format: sound) }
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

  func warm(_ voice: String, _ tone: String = "good") { if start() { ask([["voice": voice, "text": "", "tone": tone]]) } }

  func say(_ what: [Part], voice: (String) -> String) {
    stop()
    parts = what; names = what.map { voice($0.who) }; left = what.count
    if parts.isEmpty { return }
    problem = nil; speaking = true
    do { try engine.start() } catch { problem = "No sound: \(error.localizedDescription)"; speaking = false; return }
    mouth.play()
    if start() { ask(zip(names, parts).map { ["voice": $0, "text": $1.text, "tone": $1.tone] }) } else { simply(0) }
  }

  func stop() {
    turn += 1
    speaking = false; now = nil; parts = []; waiting = []
    if plainOne?.isRunning == true { plainOne?.terminate() }
    plainOne = nil
    mouth.stop()
    engine.pause()
  }
  func quit() { stop(); engine.stop(); try? script?.close(); actor?.terminate() }

  private func ask(_ parts: [[String: String]]) {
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
        DispatchQueue.main.async { MainActor.assumeIsolated { if Int(n[0]) == self.turn, self.simpleTurn != self.turn { if data.isEmpty { self.simply(Int(n[1])) } else { self.play(Int(n[1]), data) } } } }
      }
      DispatchQueue.main.async { MainActor.assumeIsolated { if self.actor === p { self.gone() } } }
    }
    return true
  }
  private func gone() {
    actor = nil; script = nil
    if speaking, left > 0, simpleTurn != turn { simply(parts.count - left) }
  }

  private func simply(_ i: Int) {
    guard i < parts.count else { return }
    simpleTurn = turn
    let mine = turn, p = Process(), out = Pipe(), name = names[i]
    p.executableURL = URL(fileURLWithPath: simple)
    p.arguments = ["generate", "--quiet", "--voice", VOICES.contains(name) ? name : name == "meera" ? "jane" : "michael", "--output-path", "-", "--text=\(withoutTags(parts[i].text))"]
    p.standardOutput = out; p.standardError = FileHandle.nullDevice
    do { try p.run() } catch { problem = "No voice: \(error.localizedDescription)"; return stop() }
    plainOne = p
    DispatchQueue.global(qos: .userInitiated).async {
      let data = Data(out.fileHandleForReading.readDataToEndOfFile().dropFirst(44))
      DispatchQueue.main.async { MainActor.assumeIsolated {
        guard self.turn == mine else { return }
        if data.isEmpty { self.stop(); self.problem = "The voice did not start. Run notch/install.sh again."; return }
        self.play(i, data)
        self.simply(i + 1)
      } }
    }
  }

  private func buffer(_ frames: Int) -> AVAudioPCMBuffer {
    let b = AVAudioPCMBuffer(pcmFormat: sound, frameCapacity: AVAudioFrameCount(frames))!
    b.frameLength = AVAudioFrameCount(frames)
    return b
  }

  private func play(_ i: Int, _ data: Data) {
    let count = data.count / 2, mine = turn, piece = buffer(count + 2400)
    data.withUnsafeBytes { raw in for f in 0..<count { piece.floatChannelData![0][f] = Float(Int16(littleEndian: raw.loadUnaligned(fromByteOffset: f * 2, as: Int16.self))) / 32768 } }
    for f in count..<count + 2400 { piece.floatChannelData![0][f] = 0 }
    left -= 1
    waiting.append(parts[i])
    if waiting.count == 1 { now = parts[i] }
    mouth.scheduleBuffer(piece, completionCallbackType: .dataPlayedBack) { _ in
      DispatchQueue.main.async { MainActor.assumeIsolated {
        guard self.turn == mine else { return }
        self.waiting.removeFirst()
        if let next = self.waiting.first { self.now = next } else if self.left == 0 { self.stop() }
      } }
    }
  }
}

func memoryIsShort() -> Bool {
  var level = Int32(1), size = MemoryLayout<Int32>.size
  return sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0 && level >= 4
}
