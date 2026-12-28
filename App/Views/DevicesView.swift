import SwiftUI

/// Finds nearby controllers and manages the strips the person has added.
struct DevicesView: View {
  @Environment(LightController.self) private var lights
  @Environment(\.dismiss) private var dismiss

  private var bluetooth: BluetoothManager { lights.bluetooth }

  var body: some View {
    NavigationStack {
      PanelList {
        if bluetooth.availability != .poweredOn {
          Section {
            BluetoothStatusRow(availability: bluetooth.availability)
          }
        }

        if !lights.devices.isEmpty {
          Section {
            ForEach(lights.devices) { device in
              NavigationLink(value: device.id) {
                DeviceRow(device: device)
              }
            }
            .onDelete { offsets in
              let removed = offsets.map { lights.devices[$0] }
              for device in removed {
                lights.forget(device)
              }
            }
          } header: {
            Text("My Strips")
          } footer: {
            Text("Strips with a check follow the controls on the home screen, so several can change together.")
          }
        }

        if bluetooth.availability == .poweredOn {
          Section {
            if bluetooth.nearby.isEmpty {
              HStack(spacing: 12) {
                ProgressView()
                Text("Looking for LED controllers…")
                  .foregroundStyle(.secondary)
              }
              .padding(.vertical, 6)
            } else {
              ForEach(bluetooth.nearby) { found in
                NearbyRow(device: found) {
                  withAnimation(.smooth) { lights.add(found) }
                }
              }
            }
          } header: {
            Text("Nearby")
          } footer: {
            Text("Plug in your strip and close its original app first. Most controllers accept only one connection at a time.")
          }
        }

        Section {
          Toggle(
            "Show All Bluetooth Devices",
            isOn: Binding(get: { bluetooth.showsAllDevices }, set: { bluetooth.setShowsAllDevices($0) })
          )
        } footer: {
          Text("Turn this on if your controller has an unusual name. If Glowstrip doesn’t recognize it, choose a Controller Type in the strip’s settings.")
        }

        Section {
          ForEach(ControllerFamily.byPopularity) { family in
            VStack(alignment: .leading, spacing: 2) {
              Text(family.title)
              Text(family.appNames)
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .padding(.vertical, 1)
            .accessibilityElement(children: .combine)
          }
        } header: {
          Text("Supported Controllers")
        } footer: {
          Text("Glowstrip controls 4-pin RGB strips, such as 5050 and 2835 LEDs, through these Bluetooth controllers. The apps listed are the ones they usually come with.")
        }

        AboutSection()
      }
      .navigationTitle("LED Strips")
      .navigationBarTitleDisplayMode(.inline)
      .navigationDestination(for: UUID.self) { id in
        if let device = lights.device(id) {
          DeviceDetailView(device: device)
        }
      }
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button("Done") { dismiss() }
        }
        ToolbarItem(placement: .sheetLeading) {
          RefreshButton()
        }
      }
      .refreshable {
        bluetooth.refresh()
        while bluetooth.isRefreshing, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(200)) }
      }
    }
    .onAppear { bluetooth.startScan() }
    .onDisappear { bluetooth.stopScan() }
  }
}

/// Who made Glowstrip, with a link to their GitHub.
private struct AboutSection: View {
  private static let githubURL = URL(string: "https://github.com/TheDoctor200")!
  /// Keeps the GitHub mark in step with the text size.
  @ScaledMetric(relativeTo: .body) private var markSize = 20.0

  private static let issuesURL = "https://github.com/TheDoctor200/Glowstrip/issues/new"

  private var versionNumber: String {
    let info = Bundle.main.infoDictionary
    let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
    let build = info?["CFBundleVersion"] as? String ?? "1"
    return "\(short) (\(build))"
  }

  private var version: String { "Version \(versionNumber)" }

  var body: some View {
    Section("About") {
      HStack(spacing: 14) {
        Image("IconPreview-Default")
          .resizable()
          .frame(width: 52, height: 52)
          .clipShape(.rect(cornerRadius: 12, style: .continuous))
          .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 2) {
          Text("Glowstrip")
            .font(.headline)
          Text(version)
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
      }
      .padding(.vertical, 2)
      .accessibilityElement(children: .combine)
      LabeledContent("Made by", value: "TheDoctor200")
      Link(destination: URL(string: "https://phosphoricons.com")!) {
        LabeledContent("Icons by", value: "Phosphor Icons")
      }
      issueLink("Report a Bug", systemImage: "ladybug.fill", template: "bug_report.yml")
      issueLink("Request a Controller", systemImage: "antenna.radiowaves.left.and.right", template: "controller_request.yml")
      Link(destination: Self.githubURL) {
        HStack {
          Label {
            Text("TheDoctor200 on GitHub")
          } icon: {
            Image("GitHubMark")
              .resizable()
              .scaledToFit()
              .frame(width: markSize, height: markSize)
              .accessibilityHidden(true)
          }
          Spacer()
          Image(systemName: "arrow.up.right")
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.tertiary)
            .accessibilityHidden(true)
        }
      }
    }
  }

  /// Opens a GitHub issue form, with the app and iOS versions filled in.
  private func issueLink(_ title: String, systemImage: String, template: String) -> some View {
    var components = URLComponents(string: Self.issuesURL)
    components?.queryItems = [
      URLQueryItem(name: "template", value: template),
      URLQueryItem(name: "app-version", value: versionNumber),
      URLQueryItem(name: "ios-version", value: Platform.systemVersion),
    ]
    return Link(destination: components?.url ?? Self.githubURL) {
      HStack {
        Label(title, systemImage: systemImage)
        Spacer()
        Image(systemName: "arrow.up.right")
          .font(.footnote.weight(.semibold))
          .foregroundStyle(.tertiary)
          .accessibilityHidden(true)
      }
    }
  }
}

private struct BluetoothStatusRow: View {
  let availability: BluetoothManager.Availability
  @Environment(\.openURL) private var openURL

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Label(title, systemImage: "antenna.radiowaves.left.and.right.slash")
        .font(.headline)
      Text(message)
        .font(.subheadline)
        .foregroundStyle(.secondary)
      if availability == .unauthorized, let url = SystemSettings.bluetooth.url {
        Button("Open Settings") { openURL(url) }
          .buttonStyle(.borderedProminent)
      }
    }
    .padding(.vertical, 6)
  }

  private var title: String {
    switch availability {
    case .poweredOff: "Bluetooth Is Off"
    case .unauthorized: "Bluetooth Access Is Off"
    case .unsupported: "Bluetooth Isn’t Available"
    default: "Starting Bluetooth…"
    }
  }

  private var message: String {
    switch availability {
    case .poweredOff: "Turn on Bluetooth in Control Center or Settings to connect to your strips."
    case .unauthorized: "Allow Glowstrip to use Bluetooth so it can find and control your strips."
    case .unsupported: "This device can’t use Bluetooth. Open Glowstrip on your iPhone to control your strips."
    default: "One moment while Bluetooth gets ready."
    }
  }
}

private struct DeviceRow: View {
  let device: LightDevice

  var body: some View {
    let isLit = device.isReady && device.isOn
    HStack(spacing: 14) {
      ZStack {
        Circle()
          .fill(isLit ? device.displayColor.vivid.color.opacity(0.25) : Color.white.opacity(0.08))
        Image(systemName: "light.strip.2.fill")
          .foregroundStyle(isLit ? device.displayColor.vivid.color : Color.secondary)
      }
      .frame(width: 40, height: 40)
      VStack(alignment: .leading, spacing: 2) {
        Text(device.name)
          .font(.body.weight(.semibold))
        Text("\(device.statusText) · \(device.family.title)")
          .font(.caption)
          .foregroundStyle(.secondary)
      }
      Spacer(minLength: 8)
      if device.isIncluded {
        Image(systemName: "checkmark.circle.fill")
          .foregroundStyle(.tint)
          .accessibilityLabel("Follows the controls")
      }
    }
    .padding(.vertical, 2)
  }
}

private struct NearbyRow: View {
  let device: NearbyDevice
  var onAdd: () -> Void

  var body: some View {
    Button(action: onAdd) {
      HStack(spacing: 14) {
        Image(systemName: device.isLikelyLED ? "light.strip.2" : "dot.radiowaves.left.and.right")
          .font(.title3)
          .foregroundStyle(.tint)
          .frame(width: 40, height: 40)
        VStack(alignment: .leading, spacing: 2) {
          Text(device.displayName)
            .font(.body.weight(.semibold))
          Text(device.isPairedWithHaoDeng ? "Paired with the Hao Deng app" : device.family?.title ?? (device.isLikelyLED ? "LED controller" : "Unknown device"))
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        Spacer(minLength: 8)
        Image(systemName: "cellularbars", variableValue: device.signal)
          .foregroundStyle(.secondary)
        Image(systemName: "plus.circle.fill")
          .font(.title2)
          .foregroundStyle(.tint)
      }
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .accessibilityLabel("Add \(device.displayName)")
    .accessibilityValue("\(device.family?.title ?? "Unknown type"), signal \(Int(device.signal * 100)) percent")
  }
}

/// Settings for one strip.
struct DeviceDetailView: View {
  let device: LightDevice
  @Environment(LightController.self) private var lights
  @Environment(\.dismiss) private var dismiss
  @State private var name = ""
  @State private var meshName = ""
  @State private var meshPassword = ""
  @State private var isConfirmingRemoval = false
  @State private var testColor: String?

  private static let testColors: [(name: String, color: RGB)] = [("Red", .red), ("Green", .green), ("Blue", .blue)]

  var body: some View {
    Form {
      Section("Name") {
        TextField("Strip name", text: $name)
          .submitLabel(.done)
          .onChange(of: name) { lights.rename(device, to: name) }
      }

      Section {
        Toggle(
          "Follow Main Controls",
          isOn: Binding(get: { device.isIncluded }, set: { lights.setIncluded(device, $0) })
        )
        Toggle("Power", isOn: Binding(get: { device.isOn }, set: { lights.setPower($0, for: device) }))
          .disabled(!device.isReady)
      } footer: {
        Text("Strips that follow the main controls change with the color wheel, brightness and effects.")
      }

      Section {
        NavigationLink {
          StripScheduleView(device: device)
        } label: {
          LabeledContent {
            Text(device.schedules.filter(\.isEnabled).isEmpty ? "Off" : "\(device.schedules.filter(\.isEnabled).count) on")
          } label: {
            Label { Text("Schedule") } icon: { AppIcon("Schedule", size: 22) }
          }
        }
      }

      Section("Status") {
        LabeledContent("Connection", value: device.statusText)
        LabeledContent("Controller", value: device.family.title)
        if let rssi = device.rssi {
          LabeledContent("Signal", value: "\(rssi) dBm")
        }
      }

      Section {
        Picker(
          "Color Order",
          selection: Binding(
            get: { device.colorOrder },
            set: { order in
              lights.setColorOrder(order, for: device)
              if let testColor, let color = Self.testColors.first(where: { $0.name == testColor })?.color {
                lights.showTestColor(color, on: device)
              }
            }
          )
        ) {
          ForEach(ColorOrder.allCases) { order in
            Text(order.label).tag(order)
          }
        }
        HStack(spacing: 10) {
          ForEach(Self.testColors, id: \.name) { item in
            Button {
              testColor = item.name
              lights.showTestColor(item.color, on: device)
            } label: {
              Text(item.name)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(Capsule().fill(item.color.color.opacity(testColor == item.name ? 0.9 : 0.35)))
                .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Test \(item.name)")
            .accessibilityAddTraits(testColor == item.name ? .isSelected : [])
          }
        }
        .disabled(!device.isReady)
        .padding(.vertical, 2)
      } header: {
        Text("Colors")
      } footer: {
        Text("If the strip shows the wrong colors, \(Platform.tap.lowercased()) a test color and change the order until the strip matches.")
      }

      if device.family == .haoDeng {
        Section {
          TextField("Mesh Name", text: $meshName, prompt: Text(device.advertisedName.isEmpty ? TelinkMesh.defaultName : device.advertisedName))
            #if os(iOS)
            .textInputAutocapitalization(.never)
            #endif
            .autocorrectionDisabled()
          SecureField("Mesh Password", text: $meshPassword, prompt: Text("Factory password"))
          Button("Connect with These Details", systemImage: "key.fill") {
            lights.bluetooth.updateMeshLogin(device, name: meshName, password: meshPassword)
          }
        } header: {
          Text("Hao Deng Login")
        } footer: {
          Text(device.isPairedWithHaoDeng
            ? "This controller is paired with the Hao Deng app and only accepts that account’s password. To use it here, choose Restore Factory Setting for it in the Hao Deng app, or switch its power on for 5 seconds and off again, 5 times in a row. Then tap Refresh."
            : "New Hao Deng controllers connect by themselves. A mesh name and password are only needed for one that’s paired with the Hao Deng app.")
        }
      }

      Section {
        Picker(
          "Controller Type",
          selection: Binding(get: { device.familyOverride }, set: { lights.setFamilyOverride($0, for: device) })
        ) {
          Text("Automatic").tag(ControllerFamily?.none)
          ForEach(ControllerFamily.allCases) { family in
            Text(family.title).tag(Optional(family))
          }
        }
      } footer: {
        Text("Glowstrip recognizes your controller automatically. Choose a type only if it’s unknown or the strip doesn’t respond, and try others until it does.")
      }

      Section {
        Button("Identify Strip", systemImage: "flashlight.on.fill") { lights.identify(device) }
          .disabled(!device.isReady)
        if device.autoConnect {
          Button("Disconnect", systemImage: "xmark.circle") { lights.bluetooth.disconnect(device) }
        } else {
          Button("Connect", systemImage: "link") { lights.bluetooth.connect(device) }
        }
      }

      Section {
        Button("Remove Strip", systemImage: "trash", role: .destructive) { isConfirmingRemoval = true }
          .tint(.red)
      }
    }
    .navigationTitle(device.name)
    .navigationBarTitleDisplayMode(.inline)
    .onAppear {
      name = device.customName ?? device.name
      meshName = device.meshName ?? ""
      meshPassword = device.meshPassword ?? ""
    }
    .onDisappear { lights.endColorTest(on: device) }
    .confirmationDialog("Remove \(device.name)?", isPresented: $isConfirmingRemoval, titleVisibility: .visible) {
      Button("Remove Strip", role: .destructive) {
        lights.forget(device)
        dismiss()
      }
    } message: {
      Text("You can add it again from Nearby.")
    }
  }
}
