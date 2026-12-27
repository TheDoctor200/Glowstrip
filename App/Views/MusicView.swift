import MediaPlayer
import SwiftUI
import UniformTypeIdentifiers

/// The Music tab: plays songs in Glowstrip and makes the strips follow them.
struct MusicView: View {
  @Environment(LightController.self) private var lights
  var onManageStrips: () -> Void
  var onShowStrip: (LightDevice) -> Void
  @State private var isImportingFiles = false
  @State private var isPickingFromLibrary = false
  @State private var notice: String?

  private var music: MusicPlayer { lights.music }

  var body: some View {
    NavigationStack {
      List {
        Section {
          DeviceBar(onManage: onManageStrips, onShowDevice: onShowStrip, inset: 16)
        }
        .listRowInsets(EdgeInsets())
        .listRowBackground(Color.clear)

        Section {
          NowPlayingPanel()
        }

        Section {
          Toggle("Sync Lights to Music", isOn: Binding(get: { lights.syncsMusic }, set: { lights.setSyncsMusic($0) }))
          MusicStylePicker(selection: Binding(get: { lights.musicStyle }, set: { lights.setMusicStyle($0) }))
            .listRowInsets(EdgeInsets(top: 10, leading: 0, bottom: 10, trailing: 0))
        } header: {
          Text("Lights")
        }

        Section {
          if music.songs.isEmpty {
            ContentUnavailableView {
              Label("No Songs Yet", systemImage: "music.note.list")
            } description: {
              Text("Add songs from your music library or Files, and your strips will pulse along.")
            } actions: {
              addMenu
                .buttonStyle(.borderedProminent)
            }
          } else {
            ForEach(music.songs) { song in
              SongRow(song: song)
            }
            .onDelete { offsets in
              let removed = offsets.map { music.songs[$0] }
              for song in removed {
                music.remove(song)
              }
            }
          }
        } header: {
          HStack {
            Text("Songs")
            Spacer()
            if music.isImporting {
              ProgressView()
                .controlSize(.small)
            }
          }
        } footer: {
          Text("Songs streamed in apps like Apple Music or Spotify are protected, so Glowstrip can’t hear them. To sync to those, play them out loud and use Mic.")
        }
      }
      .scrollContentBackground(.hidden)
      .background { AmbientGlow(strength: 0.45) }
      .navigationTitle("Music")
      .toolbar {
        ToolbarItem(placement: .topBarLeading) {
          addMenu
        }
        ToolbarItem(placement: .topBarTrailing) {
          PowerButton()
        }
      }
      .fileImporter(isPresented: $isImportingFiles, allowedContentTypes: [.audio], allowsMultipleSelection: true) { result in
        guard case let .success(urls) = result else { return }
        Task {
          let failed = await music.importFiles(urls)
          if failed > 0 { notice = "\(failed) file\(failed == 1 ? "" : "s") couldn’t be added." }
        }
      }
      .sheet(isPresented: $isPickingFromLibrary) {
        MusicLibraryPicker { items in
          Task {
            let failed = await music.importLibraryItems(items)
            if failed > 0 {
              notice = "\(failed) song\(failed == 1 ? " is" : "s are") protected or not downloaded, so Glowstrip can’t play \(failed == 1 ? "it" : "them")."
            }
          }
        }
        .ignoresSafeArea()
      }
      .alert("Some Songs Weren’t Added", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) {
        Button("OK", role: .cancel) {}
      } message: {
        Text(notice ?? "")
      }
    }
  }

  private var addMenu: some View {
    Menu {
      #if !targetEnvironment(simulator)
      Button("From Music Library", systemImage: "music.note.list") { openLibrary() }
      #endif
      Button("From Files", systemImage: "folder") { isImportingFiles = true }
    } label: {
      Label("Add Songs", systemImage: "plus")
    }
  }

  private func openLibrary() {
    switch MPMediaLibrary.authorizationStatus() {
    case .authorized:
      isPickingFromLibrary = true
    case .notDetermined:
      Task {
        if await MPMediaLibrary.requestAuthorization() == .authorized {
          isPickingFromLibrary = true
        }
      }
    default:
      notice = "Allow Glowstrip to use your music library in Settings › Apps › Glowstrip."
    }
  }
}

/// The song that's playing, with playback controls.
private struct NowPlayingPanel: View {
  @Environment(LightController.self) private var lights
  @Environment(\.appAccent) private var accent
  @State private var scrubTime: Double?

  var body: some View {
    let music = lights.music
    VStack(spacing: 14) {
      HStack(spacing: 14) {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !lights.isMusicSyncing)) { context in
          let glow = lights.isMusicSyncing ? lights.outputColor(at: context.date).vivid.color : accent
          RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(LinearGradient(colors: [glow, glow.opacity(0.35)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay {
              Image(systemName: "music.note")
                .font(.title.weight(.semibold))
                .foregroundStyle(.white)
            }
            .frame(width: 64, height: 64)
        }
        .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 3) {
          Text(music.current?.title ?? "Nothing Playing")
            .font(.headline)
            .lineLimit(1)
          Text(music.current?.artist ?? (music.songs.isEmpty ? "Add songs to get started" : "Choose a song below"))
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
        Spacer(minLength: 0)
      }

      TimelineView(.periodic(from: .now, by: 0.5)) { _ in
        let time = scrubTime ?? music.currentTime
        VStack(spacing: 2) {
          Slider(
            value: Binding(get: { time }, set: { scrubTime = $0 }),
            in: 0...max(music.duration, 1),
            onEditingChanged: { editing in
              if !editing, let target = scrubTime {
                music.seek(to: target)
                scrubTime = nil
              }
            }
          )
          .accessibilityLabel("Playback position")
          HStack {
            Text(Self.format(time))
            Spacer()
            Text("-" + Self.format(max(music.duration - time, 0)))
          }
          .font(.caption.monospacedDigit())
          .foregroundStyle(.secondary)
        }
      }
      .disabled(music.current == nil)

      HStack(spacing: 48) {
        Button("Previous", systemImage: "backward.fill") { music.previous() }
          .font(.title2)
        Button(music.isPlaying ? "Pause" : "Play", systemImage: music.isPlaying ? "pause.fill" : "play.fill") {
          music.togglePlayback()
        }
        .font(.system(size: 36))
        .contentTransition(.symbolEffect(.replace))
        Button("Next", systemImage: "forward.fill") { music.next() }
          .font(.title2)
      }
      .labelStyle(.iconOnly)
      .buttonStyle(.borderless)
      .disabled(music.songs.isEmpty)
    }
    .padding(.vertical, 6)
  }

  private static func format(_ seconds: Double) -> String {
    Duration.seconds(seconds.rounded(.down)).formatted(.time(pattern: .minuteSecond))
  }
}

private struct SongRow: View {
  let song: Song
  @Environment(LightController.self) private var lights

  var body: some View {
    let music = lights.music
    let isCurrent = music.currentID == song.id
    Button {
      music.play(song)
    } label: {
      HStack(spacing: 12) {
        Image(systemName: isCurrent && music.isPlaying ? "speaker.wave.2.fill" : "music.note")
          .foregroundStyle(isCurrent ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
          .symbolEffect(.variableColor.iterative, isActive: isCurrent && music.isPlaying)
          .frame(width: 24)
        VStack(alignment: .leading, spacing: 2) {
          Text(song.title)
            .foregroundStyle(.primary)
            .lineLimit(1)
          if let artist = song.artist {
            Text(artist)
              .font(.caption)
              .foregroundStyle(.secondary)
              .lineLimit(1)
          }
        }
        Spacer(minLength: 0)
      }
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(isCurrent ? .isSelected : [])
  }
}

/// Lets the person choose songs from their music library.
struct MusicLibraryPicker: UIViewControllerRepresentable {
  var onPick: ([MPMediaItem]) -> Void
  @Environment(\.dismiss) private var dismiss

  func makeUIViewController(context: Context) -> MPMediaPickerController {
    let picker = MPMediaPickerController(mediaTypes: .music)
    picker.allowsPickingMultipleItems = true
    // Protected and cloud-only songs can't be read, so only offer songs Glowstrip can play.
    picker.showsCloudItems = false
    picker.showsItemsWithProtectedAssets = false
    picker.prompt = "Choose songs to play in Glowstrip"
    picker.delegate = context.coordinator
    return picker
  }

  func updateUIViewController(_ controller: MPMediaPickerController, context: Context) {}

  func makeCoordinator() -> Coordinator {
    Coordinator(onPick: onPick, close: { dismiss() })
  }

  final class Coordinator: NSObject, MPMediaPickerControllerDelegate {
    let onPick: ([MPMediaItem]) -> Void
    let close: () -> Void

    init(onPick: @escaping ([MPMediaItem]) -> Void, close: @escaping () -> Void) {
      self.onPick = onPick
      self.close = close
    }

    func mediaPicker(_ mediaPicker: MPMediaPickerController, didPickMediaItems mediaItemCollection: MPMediaItemCollection) {
      onPick(mediaItemCollection.items)
      close()
    }

    func mediaPickerDidCancel(_ mediaPicker: MPMediaPickerController) {
      close()
    }
  }
}

/// Chooses how the lights react to sound.
struct MusicStylePicker: View {
  @Binding var selection: MusicStyle
  @Environment(\.appAccent) private var accent
  var inset: CGFloat = 16

  var body: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      GlassEffectContainer(spacing: 8) {
        HStack(spacing: 8) {
          ForEach(MusicStyle.allCases) { style in
            chip(style)
          }
        }
        .padding(.horizontal, inset)
        .padding(.vertical, 4)
      }
    }
    .scrollClipDisabled()
  }

  private func chip(_ style: MusicStyle) -> some View {
    let isSelected = selection == style
    return Button {
      selection = style
    } label: {
      Label(style.title, systemImage: style.symbol)
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(isSelected ? Color.primary : Color.secondary)
        .padding(.horizontal, 13)
        .padding(.vertical, 9)
        .contentShape(.capsule)
    }
    .buttonStyle(.plain)
    .glassEffect(isSelected ? .regular.tint(accent.opacity(0.5)).interactive() : .regular.interactive(), in: .capsule)
    .accessibilityAddTraits(isSelected ? .isSelected : [])
    .sensoryFeedback(.selection, trigger: isSelected) { _, new in new }
  }
}
