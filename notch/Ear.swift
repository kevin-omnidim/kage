import AVFoundation
import CoreAudio
import Speech

func microphoneInUse() -> Bool {
  var device = AudioDeviceID(0), size = UInt32(MemoryLayout<UInt32>.size), on = UInt32(0)
  var at = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultInputDevice, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
  guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &at, 0, nil, &size, &device) == noErr else { return false }
  at.mSelector = kAudioDevicePropertyDeviceIsRunningSomewhere
  return AudioObjectGetPropertyData(device, &at, 0, nil, &size, &on) == noErr && on != 0
}

func language() async -> Locale {
  let known = await SpeechTranscriber.supportedLocales
  for id in ["mul-IN", "en-IN"] { if let found = known.first(where: { $0.identifier(.bcp47) == id }) { return found } }
  return Locale(identifier: "en-US")
}

func hearer(_ language: Locale) -> SpeechTranscriber { SpeechTranscriber(locale: language, transcriptionOptions: [], reportingOptions: [.volatileResults], attributeOptions: []) }

func writeDown(_ sound: AsyncStream<AVAudioPCMBuffer>, names: [String], _ show: @escaping @Sendable (String) -> Void) async throws -> String {
  let ear = hearer(await language())
  if let missing = try await AssetInventory.assetInstallationRequest(supporting: [ear]) { try await missing.downloadAndInstall() }
  guard let wanted = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [ear]) else { throw Refused(errorDescription: "This Mac cannot write down speech.") }
  let analyzer = SpeechAnalyzer(modules: [ear], options: .init(priority: .userInitiated, modelRetention: .processLifetime))
  let context = AnalysisContext()
  context.contextualStrings[.general] = names
  try await analyzer.setContext(context)
  let words = Task {
    var sure = ""
    for try await r in ear.results {
      let text = String(r.text.characters)
      if r.isFinal { sure += text; show(sure) } else { show(sure + text) }
    }
    return sure
  }
  let (input, feed) = AsyncStream<AnalyzerInput>.makeStream()
  try await analyzer.start(inputSequence: input)
  var converter: AVAudioConverter?
  for await piece in sound {
    if converter == nil { converter = AVAudioConverter(from: piece.format, to: wanted) }
    let room = AVAudioFrameCount(Double(piece.frameLength) * wanted.sampleRate / piece.format.sampleRate) + 64
    guard let converter, let out = AVAudioPCMBuffer(pcmFormat: wanted, frameCapacity: room) else { continue }
    var given = false
    converter.convert(to: out, error: nil) { _, status in
      status.pointee = given ? .noDataNow : .haveData
      defer { given = true }
      return given ? nil : piece
    }
    if out.frameLength > 0 { feed.yield(AnalyzerInput(buffer: out)) }
  }
  feed.finish()
  try await analyzer.finalizeAndFinishThroughEndOfInput()
  return try await words.value.trimmingCharacters(in: .whitespacesAndNewlines)
}

private func listen(_ engine: AVAudioEngine, _ level: @escaping @Sendable (Double) -> Void) throws -> (AsyncStream<AVAudioPCMBuffer>, AsyncStream<AVAudioPCMBuffer>.Continuation) {
  let (sound, feed) = AsyncStream<AVAudioPCMBuffer>.makeStream(), node = engine.inputNode, format = node.outputFormat(forBus: 0)
  guard format.sampleRate > 0, format.channelCount > 0 else { throw Refused(errorDescription: "No microphone found.") }
  node.installTap(onBus: 0, bufferSize: 2048, format: format) { piece, _ in
    guard let copy = piece.copy() as? AVAudioPCMBuffer else { return }
    feed.yield(copy)
    guard let first = piece.floatChannelData?[0], piece.frameLength > 0 else { return }
    let power = (0..<Int(piece.frameLength)).reduce(Float(0)) { $0 + first[$1] * first[$1] } / Float(piece.frameLength)
    level(min(1, Double(power.squareRoot()) * 9))
  }
  engine.prepare()
  try engine.start()
  return (sound, feed)
}

@MainActor final class Ear: ObservableObject {
  @Published private(set) var heard = ""
  @Published private(set) var level = 0.0
  private var engine: AVAudioEngine?, feed: AsyncStream<AVAudioPCMBuffer>.Continuation?, writing: Task<String, Error>?

  func start(names: [String]) throws {
    switch AVCaptureDevice.authorizationStatus(for: .audio) {
    case .authorized: break
    case .notDetermined:
      AVCaptureDevice.requestAccess(for: .audio) { _ in }
      throw Refused(errorDescription: "Allow the microphone, then hold the keys again.")
    default: throw Refused(errorDescription: "Turn on the microphone for Kage Notch in System Settings, Privacy.")
    }
    cancel()
    heard = ""; level = 0
    let engine = AVAudioEngine()
    let (sound, feed) = try listen(engine) { l in DispatchQueue.main.async { MainActor.assumeIsolated { self.level = l } } }
    self.engine = engine; self.feed = feed
    writing = Task.detached { try await writeDown(sound, names: names) { t in DispatchQueue.main.async { MainActor.assumeIsolated { self.heard = t } } } }
  }

  func finish() async throws -> String {
    let mine = engine
    try? await Task.sleep(for: .milliseconds(200))
    if engine !== mine { return "" }
    let words = writing
    close()
    return try await words?.value ?? ""
  }
  func cancel() { writing?.cancel(); close() }
  private func close() {
    engine?.inputNode.removeTap(onBus: 0)
    engine?.stop()
    feed?.finish()
    engine = nil; feed = nil; writing = nil; level = 0
  }
}
