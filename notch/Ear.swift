import AVFoundation
import CoreAudio
import IOKit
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

func lidClosed() -> Bool {
  let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
  defer { IOObjectRelease(root) }
  return IORegistryEntryCreateCFProperty(root, "AppleClamshellState" as CFString, nil, 0)?.takeRetainedValue() as? Bool ?? false
}

func bestMicrophone() -> AVCaptureDevice? {
  let usual = AVCaptureDevice.default(for: .audio)
  func over(_ d: AVCaptureDevice?, _ kinds: UInt32...) -> Bool { d.map { kinds.contains(UInt32(bitPattern: $0.transportType)) } ?? false }
  guard over(usual, kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE), !lidClosed() else { return usual }
  return AVCaptureDevice.DiscoverySession(deviceTypes: [.microphone], mediaType: .audio, position: .unspecified).devices.first { over($0, kAudioDeviceTransportTypeBuiltIn) } ?? usual
}

final class Mic: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate, @unchecked Sendable {
  private let session = AVCaptureSession(), queue = DispatchQueue(label: "ear", qos: .userInitiated)
  private var feed: AsyncStream<AVAudioPCMBuffer>.Continuation?, level: @Sendable (Double) -> Void = { _ in }

  func open(_ feed: AsyncStream<AVAudioPCMBuffer>.Continuation, _ level: @escaping @Sendable (Double) -> Void) throws {
    guard let device = bestMicrophone() else { throw Refused(errorDescription: "No microphone found.") }
    let input = try AVCaptureDeviceInput(device: device), out = AVCaptureAudioDataOutput()
    self.feed = feed; self.level = level
    out.audioSettings = [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 48000, AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsNonInterleaved: false]
    out.setSampleBufferDelegate(self, queue: queue)
    guard session.canAddInput(input), session.canAddOutput(out) else { throw Refused(errorDescription: "The microphone is not available.") }
    session.addInput(input); session.addOutput(out)
    session.startRunning()
  }
  func close() { if session.isRunning { session.stopRunning() } }

  func captureOutput(_: AVCaptureOutput, didOutput piece: CMSampleBuffer, from _: AVCaptureConnection) {
    guard let kind = piece.formatDescription, piece.numSamples > 0, let copy = AVAudioPCMBuffer(pcmFormat: AVAudioFormat(cmAudioFormatDescription: kind), frameCapacity: AVAudioFrameCount(piece.numSamples)) else { return }
    copy.frameLength = copy.frameCapacity
    guard CMSampleBufferCopyPCMDataIntoAudioBufferList(piece, at: 0, frameCount: Int32(piece.numSamples), into: copy.mutableAudioBufferList) == noErr, let first = copy.floatChannelData?[0] else { return }
    feed?.yield(copy)
    let power = (0..<Int(copy.frameLength)).reduce(Float(0)) { $0 + first[$1] * first[$1] } / Float(copy.frameLength)
    level(min(1, Double(power.squareRoot()) * 9))
  }
}

@MainActor final class Ear: ObservableObject {
  @Published private(set) var heard = ""
  @Published private(set) var level = 0.0
  @Published private(set) var live = false
  private(set) var ended = Date()
  private var mic: Mic?, feed: AsyncStream<AVAudioPCMBuffer>.Continuation?, opening: Task<Void, Error>?, writing: Task<String, Error>?

  func start(names: [String], file: String? = nil) throws {
    if let file { begin(names) { _, feed in try await play(file, into: feed) }; live = true; return }
    switch AVCaptureDevice.authorizationStatus(for: .audio) {
    case .authorized: break
    case .notDetermined:
      AVCaptureDevice.requestAccess(for: .audio) { _ in }
      throw Refused(errorDescription: "Allow the microphone, then hold the keys again.")
    default: throw Refused(errorDescription: "Turn on the microphone for Kage Notch in System Settings, Privacy.")
    }
    begin(names) { mic, feed in try mic.open(feed) { l in DispatchQueue.main.async { MainActor.assumeIsolated { if self.mic === mic { self.level = l; if !self.live { self.live = true } } } } } }
  }

  private func begin(_ names: [String], _ open: @escaping @Sendable (Mic, AsyncStream<AVAudioPCMBuffer>.Continuation) async throws -> Void) {
    cancel()
    heard = ""; level = 0; live = false
    let mic = Mic(), (sound, feed) = AsyncStream<AVAudioPCMBuffer>.makeStream()
    self.mic = mic; self.feed = feed
    opening = Task.detached(priority: .userInitiated) { try await open(mic, feed) }
    writing = Task.detached { try await writeDown(sound, names: names) { t in DispatchQueue.main.async { MainActor.assumeIsolated { self.heard = t } } } }
  }

  func finish() async throws -> String {
    let mine = mic
    do { try await opening?.value } catch { if mic === mine { cancel() }; throw error }
    ended = Date()
    try? await Task.sleep(for: .milliseconds(150))
    if mic !== mine { return "" }
    if !live { cancel(); throw Refused(errorDescription: "The microphone gave no sound. Hold the keys again.") }
    let words = writing
    close()
    return try await words?.value ?? ""
  }
  func cancel() { writing?.cancel(); close() }
  private func close() {
    let old = mic, open = opening, sound = feed
    Task.detached { _ = await open?.result; old?.close(); sound?.finish() }
    mic = nil; feed = nil; opening = nil; writing = nil; level = 0
  }
}
