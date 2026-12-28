import SwiftUI

/// Sorts the strips and puts them into groups, with details on each controller.
struct OrganizeView: View {
  @Environment(LightController.self) private var lights
  @Environment(\.dismiss) private var dismiss
  @State private var naming: Naming?
  @State private var name = ""

  /// What the name being typed is for.
  private enum Naming {
    case new
    /// A new group that this strip goes into.
    case newFor(LightDevice)
    case rename(StripGroup)
  }

  private var rows: [OrganizerRow] {
    let grouped = lights.groups.flatMap { group in
      [.title(group.id)] + lights.strips(in: group).map { OrganizerRow.strip($0.id) }
    }
    return grouped + [.title(nil)] + lights.strips(in: nil).map { .strip($0.id) }
  }

  var body: some View {
    NavigationStack {
      List {
        Section {
          ForEach(rows) { row in
            switch row {
            case let .title(id):
              GroupTitleRow(group: lights.groups.first { $0.id == id }) { group in
                name = group.name
                naming = .rename(group)
              }
              .moveDisabled(true)
            case let .strip(id):
              if let device = lights.device(id) {
                OrganizerStripRow(device: device) {
                  name = ""
                  naming = .newFor(device)
                }
              }
            }
          }
          .onMove { source, destination in
            var moved = rows
            moved.move(fromOffsets: source, toOffset: destination)
            withAnimation { lights.arrange(OrganizerRow.places(in: moved)) }
          }
          ListNote(.row, note)
        } footer: {
          ListNote(.footer, note)
        }
      }
      #if os(iOS)
      // Shows the drag handles right away.
      .environment(\.editMode, .constant(.active))
      #endif
      .navigationTitle("Organize")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .sheetLeading) {
          Button("New Group", systemImage: "folder.badge.plus") {
            name = ""
            naming = .new
          }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button("Done") { dismiss() }
        }
      }
      .alert(alertTitle, isPresented: Binding(get: { naming != nil }, set: { if !$0 { naming = nil } }), presenting: naming) { naming in
        TextField("Name, such as Living Room", text: $name)
        Button("Cancel", role: .cancel) {}
        Button("Save") { save(naming) }
      }
    }
  }

  private var note: String {
    "Drag a strip\(Platform.dragHint) to sort it or move it to another group. The order also applies to the strips at the top of the other tabs."
  }

  private var alertTitle: String {
    if case .rename = naming { "Rename Group" } else { "New Group" }
  }

  private func save(_ naming: Naming) {
    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return }
    withAnimation {
      switch naming {
      case .new:
        lights.addGroup(named: trimmed)
      case let .newFor(device):
        lights.setGroup(lights.addGroup(named: trimmed).id, for: device)
      case let .rename(group):
        lights.rename(group, to: trimmed)
      }
    }
  }
}

private struct GroupTitleRow: View {
  /// `nil` for the strips without a group.
  let group: StripGroup?
  var onRename: (StripGroup) -> Void
  @Environment(LightController.self) private var lights

  var body: some View {
    HStack(spacing: 10) {
      if let group {
        AppIcon("Organize", size: 20)
          .foregroundStyle(.tint)
        Text(group.name)
          .font(.headline)
        Spacer(minLength: 8)
        Menu("Options for \(group.name)", systemImage: "ellipsis.circle") {
          Button("Rename", systemImage: "pencil") { onRename(group) }
          Button("Move Up", systemImage: "arrow.up") { withAnimation { lights.move(group, by: -1) } }
            .disabled(lights.groups.first == group)
          Button("Move Down", systemImage: "arrow.down") { withAnimation { lights.move(group, by: 1) } }
            .disabled(lights.groups.last == group)
          Divider()
          Button("Delete Group", systemImage: "trash", role: .destructive) { withAnimation { lights.delete(group) } }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .menuIndicator(.hidden)
        .fixedSize()
      } else {
        Text("No Group")
          .font(.headline)
          .foregroundStyle(.secondary)
      }
    }
    .listRowBackground(Color.white.opacity(0.1))
  }
}

/// A strip with what's known about its controller. It's a view of its own so that changes in signal
/// strength don't redraw the list while something is being dragged.
private struct OrganizerStripRow: View {
  let device: LightDevice
  var onNewGroup: () -> Void
  @Environment(LightController.self) private var lights

  var body: some View {
    HStack(spacing: 12) {
      StatusDot(device: device)
      VStack(alignment: .leading, spacing: 3) {
        Text(device.name)
          .font(.body.weight(.semibold))
        Text(device.family.title)
          .font(.subheadline)
          .foregroundStyle(.secondary)
        Text(details)
          .font(.caption)
          .foregroundStyle(.secondary)
      }
      .accessibilityElement(children: .combine)
      Spacer(minLength: 8)
      Menu("Group for \(device.name)", systemImage: "folder") {
        Picker("Group", selection: Binding(get: { lights.group(of: device)?.id }, set: { id in withAnimation { lights.setGroup(id, for: device) } })) {
          Text("No Group").tag(UUID?.none)
          ForEach(lights.groups) { Text($0.name).tag(Optional($0.id)) }
        }
        Button("New Group…", systemImage: "folder.badge.plus", action: onNewGroup)
      }
      .labelStyle(.iconOnly)
      .buttonStyle(.borderless)
      .menuIndicator(.hidden)
      .fixedSize()
    }
    .padding(.vertical, 2)
  }

  private var details: String {
    var parts = [device.statusText]
    if device.isReady, let rssi = device.rssi { parts.append("\(rssi) dBm") }
    if !device.advertisedName.isEmpty, device.advertisedName != device.name { parts.append(device.advertisedName) }
    let schedules = device.schedules.filter(\.isEnabled).count
    if schedules > 0 { parts.append(schedules == 1 ? "1 schedule" : "\(schedules) schedules") }
    return parts.joined(separator: " · ")
  }
}
