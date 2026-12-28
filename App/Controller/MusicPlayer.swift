import AVFoundation
import MediaPlayer
import Observation

/// A song copied into Glowstrip, so its sound can be analyzed while it plays.
struct Song: Identifiable, Hashable, Codable {
  let id: UUID
  var title: String
  var artist: String?
  var fileName: String
}

/// Plays songs inside Glowstrip and measures their sound for Music sync.
///
/// iOS doesn't let apps hear audio from other apps, so songs are imported from the music
/// library or Files and played here, where every beat can be measured.
@MainActor
@Observable
final class MusicPlayer {
  private(set) var songs: [Song] = []
  private(set) var currentID: UUID?
  private(set) var isPlaying = false
  private(set) var duration: TimeInterval = 0
  private(set) var isImporting = false

  /// Called when playback starts, so the lights can start syncing.
  @ObservationIgnored var onPlay: (@MainActor () -> Void)?

  @ObservationIgnored private let engine = AVAudioEngine()
  @ObservationIgnored private let node = AVAudioPlayerNode()
  @ObservationIgnored private var file: AVAudioFile?
  @ObservationIgnored private var startFrame: AVAudioFramePosition = 0
  @ObservationIgnored private var pausedTime: TimeInterval = 0
  @ObservationIgnored private var scheduleToken = 0
  @ObservationIgnored private var isTapInstalled = false
  @ObservationIgnored private var tracker = BeatTracker()
  @ObservationIgnored private var observers: [NSObjectProtocol] = []

  private static let songsKey = "music.songs"

  static var folder: URL {
    let folder = URL.documentsDirectory.appending(path: "Music", directoryHint: .isDirectory)
    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder
  }

  init() {
    engine.attach(node)
    engine.connect(node, to: engine.mainMixerNode, format: nil)
    if let data = UserDefaults.standard.data(forKey: Self.songsKey),
      let saved = try? JSONDecoder().decode([Song].self, from: data)
    {
      songs = saved.filter { FileManager.default.fileExists(atPath: Self.folder.appending(path: $0.fileName).path) }
    }
    setUpRemoteCommands()
    observeInterruptions()
  }

  var current: Song? { songs.first { $0.id == currentID } }

  /// Where playback is, in seconds.
  var currentTime: TimeInterval {
    guard isPlaying, let file, let renderTime = node.lastRenderTime,
      let playerTime = node.playerTime(forNodeTime: renderTime)
    else { return pausedTime }
    return min(Double(startFrame + playerTime.sampleTime) / file.processingFormat.sampleRate, duration)
  }

  func frame(now: TimeInterval = ProcessInfo.processInfo.systemUptime) -> AudioFrame {
    tracker.frame(now: now)
  }

  // MARK: Playback

  func play(_ song: Song) {
    do {
      let file = try AVAudioFile(forReading: Self.folder.appending(path: song.fileName))
      try activateSession()
      scheduleToken += 1
      node.stop()
      engine.connect(node, to: engine.mainMixerNode, format: file.processingFormat)
      installTapIfNeeded()
      if !engine.isRunning { try engine.start() }
      self.file = file
      currentID = song.id
      pausedTime = 0
      duration = Double(file.length) / file.processingFormat.sampleRate
      schedule(from: 0)
      node.play()
      isPlaying = true
      updateNowPlaying()
      onPlay?()
    } catch {
      isPlaying = false
    }
  }

  func togglePlayback() {
    isPlaying ? pause() : resume()
  }

  func resume() {
    guard file != nil else {
      if let first = current ?? songs.first { play(first) }
      return
    }
    do {
      try activateSession()
      if !engine.isRunning { try engine.start() }
      node.play()
      isPlaying = true
      updateNowPlaying()
      onPlay?()
    } catch {
      isPlaying = false
    }
  }

  func pause() {
    guard isPlaying else { return }
    pausedTime = currentTime
    node.pause()
    isPlaying = false
    tracker.reset()
    updateNowPlaying()
  }

  func next() {
    guard let index = songs.firstIndex(where: { $0.id == currentID }), !songs.isEmpty else { return }
    play(songs[(index + 1) % songs.count])
  }

  func previous() {
    guard let index = songs.firstIndex(where: { $0.id == currentID }), !songs.isEmpty else { return }
    if currentTime > 3 {
      seek(to: 0)
    } else {
      play(songs[(index - 1 + songs.count) % songs.count])
    }
  }

  func seek(to time: TimeInterval) {
    guard let file else { return }
    let frame = AVAudioFramePosition(min(max(time, 0), duration) * file.processingFormat.sampleRate)
    let wasPlaying = isPlaying
    scheduleToken += 1
    node.stop()
    schedule(from: frame)
    pausedTime = Double(frame) / file.processingFormat.sampleRate
    if wasPlaying { node.play() }
    updateNowPlaying()
  }

  private func activateSession() throws {
    #if os(iOS)
    try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
    try AVAudioSession.sharedInstance().setActive(true)
    #endif
  }

  private func schedule(from frame: AVAudioFramePosition) {
    guard let file else { return }
    startFrame = frame
    let remaining = AVAudioFrameCount(max(0, file.length - frame))
    guard remaining > 0 else { return }
    let token = scheduleToken
    node.scheduleSegment(
      file, startingFrame: frame, frameCount: remaining, at: nil, completionCallbackType: .dataPlayedBack,
      completionHandler: Self.completion { [weak self] in
        Task { @MainActor in self?.segmentFinished(token) }
      }
    )
  }

  private func segmentFinished(_ token: Int) {
    // Stopping for a seek or a new song also finishes the old segment; only a song that played out moves on.
    guard token == scheduleToken, isPlaying else { return }
    next()
  }

  nonisolated private static func completion(
    _ handler: @escaping @Sendable () -> Void
  ) -> @Sendable (AVAudioPlayerNodeCompletionCallbackType) -> Void {
    { @Sendable _ in handler() }
  }

  private func installTapIfNeeded() {
    guard !isTapInstalled else { return }
    isTapInstalled = true
    engine.mainMixerNode.installTap(onBus: 0, bufferSize: 1024, format: nil, block: AudioAnalysis.makeTap { [weak self] rms, bass in
      Task { @MainActor in
        self?.tracker.ingest(rms: rms, bassRMS: bass, now: ProcessInfo.processInfo.systemUptime)
      }
    })
  }

  // MARK: Library

  func remove(_ song: Song) {
    if song.id == currentID {
      scheduleToken += 1
      node.stop()
      isPlaying = false
      file = nil
      currentID = nil
      pausedTime = 0
      updateNowPlaying()
    }
    try? FileManager.default.removeItem(at: Self.folder.appending(path: song.fileName))
    songs.removeAll { $0.id == song.id }
    save()
  }

  /// Copies audio files from Files. Returns how many couldn't be added.
  func importFiles(_ urls: [URL]) async -> Int {
    isImporting = true
    defer { isImporting = false }
    var failed = 0
    for url in urls {
      let accessing = url.startAccessingSecurityScopedResource()
      let fileName = UUID().uuidString + "." + (url.pathExtension.isEmpty ? "m4a" : url.pathExtension.lowercased())
      let destination = Self.folder.appending(path: fileName)
      do {
        try FileManager.default.copyItem(at: url, to: destination)
      } catch {
        failed += 1
        if accessing { url.stopAccessingSecurityScopedResource() }
        continue
      }
      if accessing { url.stopAccessingSecurityScopedResource() }
      let details = await Self.details(of: destination, fallbackTitle: url.deletingPathExtension().lastPathComponent)
      songs.append(Song(id: UUID(), title: details.title, artist: details.artist, fileName: fileName))
      save()
    }
    return failed
  }

  #if os(iOS)
  /// Copies songs from the music library. Protected and cloud-only songs can't be read. Returns how many failed.
  func importLibraryItems(_ items: [MPMediaItem]) async -> Int {
    isImporting = true
    defer { isImporting = false }
    var failed = 0
    for item in items {
      guard let url = item.assetURL,
        let session = AVAssetExportSession(asset: AVURLAsset(url: url), presetName: AVAssetExportPresetAppleM4A)
      else {
        failed += 1
        continue
      }
      let fileName = UUID().uuidString + ".m4a"
      do {
        try await session.export(to: Self.folder.appending(path: fileName), as: .m4a)
      } catch {
        failed += 1
        continue
      }
      songs.append(Song(id: UUID(), title: item.title ?? "Untitled", artist: item.artist, fileName: fileName))
      save()
    }
    return failed
  }
  #endif

  private static func details(of url: URL, fallbackTitle: String) async -> (title: String, artist: String?) {
    let asset = AVURLAsset(url: url)
    guard let metadata = try? await asset.load(.commonMetadata) else { return (fallbackTitle, nil) }
    let titleItem = AVMetadataItem.metadataItems(from: metadata, filteredByIdentifier: .commonIdentifierTitle).first
    let artistItem = AVMetadataItem.metadataItems(from: metadata, filteredByIdentifier: .commonIdentifierArtist).first
    var title: String?
    var artist: String?
    if let titleItem { title = try? await titleItem.load(.stringValue) }
    if let artistItem { artist = try? await artistItem.load(.stringValue) }
    let trimmed = title?.trimmingCharacters(in: .whitespaces) ?? ""
    return (trimmed.isEmpty ? fallbackTitle : trimmed, artist)
  }

  private func save() {
    if let data = try? JSONEncoder().encode(songs) {
      UserDefaults.standard.set(data, forKey: Self.songsKey)
    }
  }

  // MARK: Lock Screen and interruptions

  private func updateNowPlaying() {
    guard let song = current else {
      MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
      #if os(macOS)
      MPNowPlayingInfoCenter.default().playbackState = .stopped
      #endif
      return
    }
    var info: [String: Any] = [
      MPMediaItemPropertyTitle: song.title,
      MPMediaItemPropertyPlaybackDuration: duration,
      MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
      MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
    ]
    if let artist = song.artist { info[MPMediaItemPropertyArtist] = artist }
    MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    #if os(macOS)
    // macOS can't tell by itself which app is playing.
    MPNowPlayingInfoCenter.default().playbackState = isPlaying ? .playing : .paused
    #endif
  }

  private func setUpRemoteCommands() {
    let center = MPRemoteCommandCenter.shared()
    _ = center.playCommand.addTarget { [weak self] _ in
      Task { @MainActor in self?.resume() }
      return .success
    }
    _ = center.pauseCommand.addTarget { [weak self] _ in
      Task { @MainActor in self?.pause() }
      return .success
    }
    _ = center.togglePlayPauseCommand.addTarget { [weak self] _ in
      Task { @MainActor in self?.togglePlayback() }
      return .success
    }
    _ = center.nextTrackCommand.addTarget { [weak self] _ in
      Task { @MainActor in self?.next() }
      return .success
    }
    _ = center.previousTrackCommand.addTarget { [weak self] _ in
      Task { @MainActor in self?.previous() }
      return .success
    }
    _ = center.changePlaybackPositionCommand.addTarget { [weak self] event in
      guard let position = (event as? MPChangePlaybackPositionCommandEvent)?.positionTime else { return .commandFailed }
      Task { @MainActor in self?.seek(to: position) }
      return .success
    }
  }

  private func observeInterruptions() {
    let center = NotificationCenter.default
    #if os(iOS)
    observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
      let began = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt) == AVAudioSession.InterruptionType.began.rawValue
      Task { @MainActor in if began { self?.pause() } }
    })
    observers.append(center.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] note in
      // Pause when headphones are unplugged, as other players do.
      let oldDeviceGone = (note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt) == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue
      Task { @MainActor in if oldDeviceGone { self?.pause() } }
    })
    #endif
    observers.append(center.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
      Task { @MainActor in self?.restartAfterConfigurationChange() }
    })
  }

  private func restartAfterConfigurationChange() {
    guard isPlaying else { return }
    try? engine.start()
    node.play()
  }
}
