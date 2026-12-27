import AVFoundation
import Observation

/// Listens to the microphone and turns what it hears into loudness and beats for music effects.
@MainActor
@Observable
final class AudioMonitor {
  enum Status: Equatable {
    case idle, starting, listening, denied, unavailable
  }

  private(set) var status: Status = .idle

  @ObservationIgnored private var engine: AVAudioEngine?
  @ObservationIgnored private var wantsToListen = false
  @ObservationIgnored private var level = 0.0
  @ObservationIgnored private var floorDB = -60.0
  @ObservationIgnored private var peakDB = -20.0
  @ObservationIgnored private var average = 0.0
  @ObservationIgnored private var lastBeat: TimeInterval = 0
  @ObservationIgnored private var beats = 0

  /// The latest loudness and beat information.
  func frame(now: TimeInterval = ProcessInfo.processInfo.systemUptime) -> AudioFrame {
    AudioFrame(level: level, sinceBeat: lastBeat > 0 ? now - lastBeat : 10, beats: beats)
  }

  func start() async {
    wantsToListen = true
    guard engine == nil, status != .starting else { return }
    status = .starting
    let granted = await AVAudioApplication.requestRecordPermission()
    guard wantsToListen else {
      status = .idle
      return
    }
    guard granted else {
      status = .denied
      return
    }
    do {
      let session = AVAudioSession.sharedInstance()
      try session.setCategory(.playAndRecord, mode: .measurement, options: [.mixWithOthers, .defaultToSpeaker, .allowBluetoothA2DP])
      try session.setActive(true)
      let engine = AVAudioEngine()
      let input = engine.inputNode
      let format = input.outputFormat(forBus: 0)
      guard format.sampleRate > 0, format.channelCount > 0 else {
        status = .unavailable
        return
      }
      input.installTap(onBus: 0, bufferSize: 1024, format: format, block: Self.makeTap { [weak self] rms in
        Task { @MainActor in self?.ingest(rms) }
      })
      try engine.start()
      self.engine = engine
      status = .listening
    } catch {
      status = .unavailable
    }
  }

  func stop() {
    wantsToListen = false
    if let engine {
      engine.inputNode.removeTap(onBus: 0)
      engine.stop()
      self.engine = nil
      try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
    level = 0
    status = .idle
  }

  /// Builds the tap outside the main actor, since audio arrives on a real-time thread.
  nonisolated private static func makeTap(_ handler: @escaping @Sendable (Float) -> Void) -> AVAudioNodeTapBlock {
    { buffer, _ in
      guard let samples = buffer.floatChannelData?[0] else { return }
      let count = Int(buffer.frameLength)
      guard count > 0 else { return }
      var sum: Float = 0
      for index in 0..<count {
        let sample = samples[index]
        sum += sample * sample
      }
      handler((sum / Float(count)).squareRoot())
    }
  }

  private func ingest(_ rms: Float) {
    let now = ProcessInfo.processInfo.systemUptime
    let decibels = 20 * log10(max(Double(rms), 1e-7))
    // Adapt to the room: the floor follows quiet moments and the peak follows loud ones.
    floorDB = min(decibels, floorDB + 0.04)
    peakDB = max(decibels, peakDB - 0.12)
    if peakDB - floorDB < 14 { peakDB = floorDB + 14 }
    let loudness = min(max((decibels - floorDB) / (peakDB - floorDB), 0), 1)
    level += (loudness - level) * (loudness > level ? 0.65 : 0.18)

    average = average * 0.93 + loudness * 0.07
    if loudness > average * 1.25 + 0.1, loudness > 0.35, now - lastBeat > 0.22 {
      lastBeat = now
      beats &+= 1
    }
  }
}
