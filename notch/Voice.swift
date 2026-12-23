import AVFoundation

let VOICES = ["michael", "jane", "marius", "alba", "george", "vera", "charles", "eve", "paul", "mary", "peter_yearsley", "caro_davy"]

@MainActor final class Voice: ObservableObject {
  @Published private(set) var speaking = false
  @Published private(set) var problem: String?
  private let engine = AVAudioEngine(), mouth = AVAudioPlayerNode()
  private let sound = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 24000, channels: 1, interleaved: false)!
  private var maker: Process?, turn = 0
  private let program = Kage.env["KAGE_VOICE_BIN"] ?? Bundle.main.bundlePath + "/Contents/Resources/pocket-tts"

  init() { engine.attach(mouth); engine.connect(mouth, to: engine.mainMixerNode, format: sound) }

  func voice(of id: String, look: Int) -> String { UserDefaults.standard.string(forKey: "voice-\(id)") ?? VOICES[look % VOICES.count] }
  func choose(_ voice: String, for id: String) { UserDefaults.standard.set(voice, forKey: "voice-\(id)") }

  func say(_ text: String, as voice: String) {
    stop()
    let mine = turn, p = Process(), out = Pipe(), format = sound
    p.executableURL = URL(fileURLWithPath: program)
    p.arguments = ["generate", "--quiet", "--voice", voice, "--output-path", "-", "--text=\(text)"]
    p.standardOutput = out
    p.standardError = FileHandle.nullDevice
    do { try engine.start(); try p.run() } catch { problem = "No voice: \(error.localizedDescription)"; return }
    problem = nil; speaking = true; maker = p
    mouth.play()
    DispatchQueue.global(qos: .userInitiated).async {
      var rest = Data(), header = 44, made = false
      while case let more = out.fileHandleForReading.availableData, !more.isEmpty {
        rest.append(more)
        if header > 0 { let cut = min(header, rest.count); rest = Data(rest.dropFirst(cut)); header -= cut }
        let count = rest.count / 2
        guard count > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)) else { continue }
        buffer.frameLength = AVAudioFrameCount(count)
        rest.withUnsafeBytes { raw in for i in 0..<count { buffer.floatChannelData![0][i] = Float(Int16(littleEndian: raw.loadUnaligned(fromByteOffset: i * 2, as: Int16.self))) / 32768 } }
        rest = Data(rest.dropFirst(count * 2))
        made = true
        DispatchQueue.main.async { MainActor.assumeIsolated { if self.turn == mine { self.mouth.scheduleBuffer(buffer, completionHandler: nil) } } }
      }
      let any = made
      DispatchQueue.main.async { MainActor.assumeIsolated { self.finish(mine, any) } }
    }
  }

  private func finish(_ mine: Int, _ made: Bool) {
    guard turn == mine else { return }
    if !made { stop(); problem = "The voice did not start. Run notch/install.sh again."; return }
    let last = AVAudioPCMBuffer(pcmFormat: sound, frameCapacity: 2400)!
    last.frameLength = 2400
    mouth.scheduleBuffer(last, completionCallbackType: .dataPlayedBack) { _ in
      DispatchQueue.main.async { MainActor.assumeIsolated { if self.turn == mine { self.stop() } } }
    }
  }

  func stop() {
    turn += 1
    speaking = false
    if maker?.isRunning == true { maker?.terminate() }
    maker = nil
    mouth.stop()
    engine.stop()
  }
}
