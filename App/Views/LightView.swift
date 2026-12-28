import SwiftUI

/// The Light tab: a color wheel, or a warm-to-cool white wheel, with brightness and quick colors.
struct LightView: View {
  @Environment(LightController.self) private var lights
  var onManageStrips: () -> Void
  @State private var isShowingSettings = false
  @State private var isShowingSchedules = false

  var body: some View {
    NavigationStack {
      GeometryReader { proxy in
        let isWide = proxy.size.width > proxy.size.height && proxy.size.width > 600
        VStack(spacing: 0) {
          DeviceBar(onManage: onManageStrips)
            .padding(.top, 4)
          if isWide {
            wideLayout
          } else {
            compactLayout
          }
        }
      }
      .background { AmbientGlow() }
      .navigationTitle("Glowstrip")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        #if os(iOS)
        ToolbarItem(placement: .topBarLeading) {
          Button("Settings", image: .Icons.settings) { isShowingSettings = true }
        }
        #endif
        ToolbarItem(placement: .topBarTrailing) {
          Button("Schedule", image: .Icons.schedule) { isShowingSchedules = true }
        }
        ToolbarSpacer(.fixed, placement: .topBarTrailing)
        ToolbarItem(placement: .topBarTrailing) {
          PowerButton()
        }
      }
      .sheet(isPresented: $isShowingSchedules) {
        SchedulesView()
          .sheetSize()
      }
      #if os(iOS)
      .sheet(isPresented: $isShowingSettings) {
        SettingsView()
      }
      #endif
    }
  }

  // MARK: Layouts

  private var compactLayout: some View {
    VStack(spacing: 16) {
      modePicker
        .padding(.horizontal, 20)
      wheel
        .padding(.horizontal, 30)
        .padding(.vertical, 6)
        .frame(maxWidth: 460, maxHeight: .infinity)
      ColorInfoRow()
        .padding(.horizontal, 20)
      paletteRow
      BrightnessControl()
        .padding(.horizontal, 20)
    }
    .padding(.top, 10)
    .padding(.bottom, 16)
  }

  private var wideLayout: some View {
    HStack(spacing: 12) {
      wheel
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      VStack(spacing: 16) {
        Spacer(minLength: 0)
        modePicker
          .padding(.horizontal, 20)
        ColorInfoRow()
          .padding(.horizontal, 20)
        paletteRow
        BrightnessControl()
          .padding(.horizontal, 20)
        Spacer(minLength: 0)
      }
      .frame(width: 400)
    }
  }

  // MARK: Pieces

  private var modePicker: some View {
    Picker(
      "Mode",
      selection: Binding(
        get: { lights.mode },
        set: { newMode in
          withAnimation(.spring(response: 0.45, dampingFraction: 0.86)) { lights.setMode(newMode) }
        }
      )
    ) {
      ForEach(LightMode.allCases) { mode in
        Text(mode.title).tag(mode)
      }
    }
    .pickerStyle(.segmented)
    .labelsHidden()
    .frame(maxWidth: 280)
  }

  private var wheel: some View {
    ZStack {
      if lights.mode == .color {
        ColorWheel(
          hue: lights.hue,
          saturation: lights.saturation,
          onSelect: { lights.selectColor(hue: $0, saturation: $1) },
          onCommit: { lights.persist() }
        )
        .transition(.opacity.combined(with: .scale(scale: 0.92)))
      } else {
        WhiteWheel(
          point: lights.whitePoint,
          onSelect: { lights.selectWhite(point: $0) },
          onCommit: { lights.persist() }
        )
        .transition(.opacity.combined(with: .scale(scale: 0.92)))
      }
    }
    // While an effect plays, the wheel steps back; touching it returns to a steady color.
    .saturation(lights.activeEffect == nil ? 1 : 0.35)
    .opacity(lights.isOn ? (lights.activeEffect == nil ? 1 : 0.75) : 0.4)
    .animation(.smooth(duration: 0.35), value: lights.isOn)
    .animation(.smooth(duration: 0.35), value: lights.activeEffectID)
  }

  @ViewBuilder private var paletteRow: some View {
    if lights.mode == .color {
      SwatchRow()
        .transition(.opacity)
    } else {
      WhitePresetRow()
        .transition(.opacity)
    }
  }
}
