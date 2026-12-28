import AVFoundation
import Observation

/// Turns loudness into a smooth level and beats, adapting to how loud the sound is.
struct BeatTracker {
  /// 0 reacts only to loud sound, 1 reacts to quiet sound too.
  var sensitivity = 0.6
  private(set) var level = 0.0
  private var lastBeat: TimeInterval = 0
  private var beats = 0
  private var average = 0.0
  private var loudness = RangeTracker()
  private var bass = RangeTracker()

  mutating func ingest(rms: Float, bassRMS: Float, now: TimeInterval) {
    let gain = 0.6 + sensitivity * 0.8
    let loud = min(loudness.normalize(rms) * gain, 1)
    let punch = min(bass.normalize(bassRMS) * gain, 1)
    level += (loud - level) * (loud > level ? 0.65 : 0.18)
    // Beats are jumps in bass energy above its recent average.
    average = average * 0.93 + punch * 0.07
    let threshold = 1.35 - sensitivity * 0.25
    if punch > average * threshold + 0.08, punch > 0.3, now - lastBeat > 0.22 {
      lastBeat = now
      beats &+= 1
    }
  }

  func frame(now: TimeInterval) -> AudioFrame {
    AudioFrame(level: level, sinceBeat: lastBeat > 0 ? now - lastBeat : 10, beats: beats)
  }

  mutating func reset() {
    level = 0
    average = 0
  }
}

/// Follows the quietest and loudest recent sound, so levels make sense in any room or at any volume.
struct RangeTracker {
  private var floor = -60.0
  private var peak = -20.0

  mutating func normalize(_ rms: Float) -> Double {
    let decibels = 20 * log10(max(Double(rms), 1e-7))
    floor = min(decibels, floor + 0.04)
    peak = max(decibels, peak - 0.12)
    if peak - floor < 14 { peak = floor + 14 }
    return min(max((decibels - floor) / (peak - floor), 0), 1)
  }
}

/// Measures audio buffers on the real-time audio thread.
enum AudioAnalysis {
  private final class FilterState: @unchecked Sendable {
    var value: Float = 0
  }

  /// A tap that reports the loudness of each buffer and of its bass below about 150 Hz.
  static func makeTap(_ handler: @escaping @Sendable (_ rms: Float, _ bassRMS: Float) -> Void) -> AVAudioNodeTapBlock {
    let filter = FilterState()
    return { buffer, _ in
      guard let samples = buffer.floatChannelData?[0] else { return }
      let count = Int(buffer.frameLength)
      guard count > 0 else { return }
      let alpha = 1 - exp(-2 * Float.pi * 150 / Float(buffer.format.sampleRate))
      var sum: Float = 0
      var bassSum: Float = 0
      var low = filter.value
      for index in 0..<count {
        let sample = samples[index]
        sum += sample * sample
        low += alpha * (sample - low)
        bassSum += low * low
      }
      filter.value = low
      handler((sum / Float(count)).squareRoot(), (bassSum / Float(count)).squareRoot())
    }
  }
}

/// Listens to the device's microphone for the Mic tab.
@MainActor
@Observable
final class AudioMonitor {
  enum Status: Equatable {
    case idle, starting, listening, denied, unavailable
  }

  private(set) var status: Status = .idle

  @ObservationIgnored private var engine: AVAudioEngine?
  @ObservationIgnored private var wantsToListen = false
  @ObservationIgnored private var tracker = BeatTracker()

  var sensitivity: Double {
    get { tracker.sensitivity }
    set { tracker.sensitivity = newValue }
  }

  /// The latest loudness and beat information.
  func frame(now: TimeInterval = ProcessInfo.processInfo.systemUptime) -> AudioFrame {
    tracker.frame(now: now)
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
      #if os(iOS)
      let session = AVAudioSession.sharedInstance()
      try session.setCategory(.playAndRecord, mode: .measurement, options: [.mixWithOthers, .defaultToSpeaker, .allowBluetoothA2DP])
      try session.setActive(true)
      #endif
      let engine = AVAudioEngine()
      let input = engine.inputNode
      let format = input.outputFormat(forBus: 0)
      guard format.sampleRate > 0, format.channelCount > 0 else {
        status = .unavailable
        return
      }
      input.installTap(onBus: 0, bufferSize: 1024, format: format, block: AudioAnalysis.makeTap { [weak self] rms, bass in
        Task { @MainActor in self?.ingest(rms: rms, bass: bass) }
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
      #if os(iOS)
      try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
      #endif
    }
    tracker.reset()
    status = .idle
  }

  private func ingest(rms: Float, bass: Float) {
    tracker.ingest(rms: rms, bassRMS: bass, now: ProcessInfo.processInfo.systemUptime)
  }
}
