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

private let spokenIn = Task { await language() }
func language() async -> Locale {
  let known = await SpeechTranscriber.supportedLocales
  for id in ["mul-IN", "en-IN"] { if let found = known.first(where: { $0.identifier(.bcp47) == id }) { return found } }
  return Locale(identifier: "en-US")
}

func hearer(_ language: Locale) -> SpeechTranscriber { SpeechTranscriber(locale: language, transcriptionOptions: [], reportingOptions: [.volatileResults], attributeOptions: []) }

func writeDown(_ sound: AsyncStream<AVAudioPCMBuffer>, names: [String], _ show: @escaping @Sendable (String) -> Void) async throws -> String {
  let ear = hearer(await spokenIn.value)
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

func play(_ file: String, into feed: AsyncStream<AVAudioPCMBuffer>.Continuation) async throws {
  let from = try AVAudioFile(forReading: URL(fileURLWithPath: file)), size = AVAudioFrameCount(from.processingFormat.sampleRate / 20)
  while from.framePosition < from.length, let piece = AVAudioPCMBuffer(pcmFormat: from.processingFormat, frameCapacity: size) {
    try from.read(into: piece, frameCount: size)
    feed.yield(piece)
    try await Task.sleep(for: .milliseconds(50))
  }
}

private func listen(_ engine: AVAudioEngine, _ feed: AsyncStream<AVAudioPCMBuffer>.Continuation, _ level: @escaping @Sendable (Double) -> Void) throws {
  let node = engine.inputNode, format = node.outputFormat(forBus: 0)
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
}

@MainActor final class Ear: ObservableObject {
  @Published private(set) var heard = ""
  @Published private(set) var level = 0.0
  private(set) var ended = Date()
  private var engine: AVAudioEngine?, feed: AsyncStream<AVAudioPCMBuffer>.Continuation?, opening: Task<Void, Error>?, writing: Task<String, Error>?

  func start(names: [String], file: String? = nil) throws {
    if let file { return begin(names) { _, feed in try await play(file, into: feed) } }
    switch AVCaptureDevice.authorizationStatus(for: .audio) {
    case .authorized: break
    case .notDetermined:
      AVCaptureDevice.requestAccess(for: .audio) { _ in }
      throw Refused(errorDescription: "Allow the microphone, then hold the keys again.")
    default: throw Refused(errorDescription: "Turn on the microphone for Kage Notch in System Settings, Privacy.")
    }
    begin(names) { engine, feed in try listen(engine, feed) { l in DispatchQueue.main.async { MainActor.assumeIsolated { if self.engine === engine { self.level = l } } } } }
  }

  private func begin(_ names: [String], _ open: @escaping @Sendable (AVAudioEngine, AsyncStream<AVAudioPCMBuffer>.Continuation) async throws -> Void) {
    cancel()
    heard = ""; level = 0
    let engine = AVAudioEngine(), (sound, feed) = AsyncStream<AVAudioPCMBuffer>.makeStream()
    self.engine = engine; self.feed = feed
    opening = Task.detached(priority: .userInitiated) { try await open(engine, feed) }
    writing = Task.detached { try await writeDown(sound, names: names) { t in DispatchQueue.main.async { MainActor.assumeIsolated { self.heard = t } } } }
  }

  func finish() async throws -> String {
    let mine = engine
    do { try await opening?.value } catch { if engine === mine { cancel() }; throw error }
    ended = Date()
    try? await Task.sleep(for: .milliseconds(150))
    if engine !== mine { return "" }
    let words = writing
    close()
    return try await words?.value ?? ""
  }
  func cancel() { writing?.cancel(); close() }
  private func close() {
    let old = engine, open = opening, sound = feed
    Task.detached { _ = await open?.result; if old?.isRunning == true { old?.inputNode.removeTap(onBus: 0); old?.stop() }; sound?.finish() }
    engine = nil; feed = nil; opening = nil; writing = nil; level = 0
  }
}
