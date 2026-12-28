import SwiftUI

/// The schedules of every strip, or of one.
struct SchedulesView: View {
  @Environment(LightController.self) private var lights
  @Environment(\.dismiss) private var dismiss
  var only: LightDevice?

  var body: some View {
    NavigationStack {
      Group {
        if let only {
          StripScheduleView(device: only)
        } else if lights.devices.isEmpty {
          ContentUnavailableView {
            Label { Text("No Strips Yet") } icon: { AppIcon("Schedule", size: 52) }
          } description: {
            Text("Add an LED strip first. Then set when it turns on and off.")
          }
        } else {
          ScheduleList(devices: lights.devices, showsNames: true)
        }
      }
      .navigationTitle("Schedule")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button("Done") { dismiss() }
        }
      }
    }
  }
}

/// The schedule of one strip.
struct StripScheduleView: View {
  let device: LightDevice

  var body: some View {
    ScheduleList(devices: [device], showsNames: false)
    .navigationTitle("Schedule")
    .navigationBarTitleDisplayMode(.inline)
  }
}

/// The schedules of some strips, and the editor for them.
private struct ScheduleList: View {
  let devices: [LightDevice]
  var showsNames: Bool
  @State private var editing: Target?

  struct Target: Identifiable {
    let device: LightDevice
    let profile: ScheduleProfile
    var id: UUID { profile.id }
  }

  var body: some View {
    PanelList {
      NotificationHint()
      ForEach(devices) { device in
        StripScheduleSection(device: device, showsName: showsNames) { editing = Target(device: device, profile: $0) }
      }
    }
    // This has to stay on the list. On a section, every row would present its own copy of the editor,
    // and they'd close each other along with this screen.
    .sheet(item: $editing) { target in
      ScheduleEditor(device: target.device, profile: target.profile)
        .sheetSize(width: 460, height: 540)
    }
  }
}

/// Explains why reminders are missing when notifications are off.
private struct NotificationHint: View {
  @Environment(LightController.self) private var lights
  @Environment(\.openURL) private var openURL

  var body: some View {
    if lights.schedule.isMissingNotifications, lights.devices.contains(where: { !lights.schedule.appEvents(of: $0).isEmpty }) {
      Section {
        VStack(alignment: .leading, spacing: 10) {
          Text("Notifications Are Off")
            .font(.headline)
          Text("Some strips can’t keep time by themselves. Allow notifications so Glowstrip can remind you when it isn’t open.")
            .font(.subheadline)
            .foregroundStyle(.secondary)
          Button("Open Settings") {
            if let url = SystemSettings.notifications.url { openURL(url) }
          }
          .buttonStyle(.borderedProminent)
        }
        .padding(.vertical, 6)
      }
    }
  }
}

private struct StripScheduleSection: View {
  let device: LightDevice
  var showsName: Bool
  var onEdit: (ScheduleProfile) -> Void
  @Environment(LightController.self) private var lights

  var body: some View {
    Section {
      ForEach(device.schedules) { profile in
        ScheduleRow(profile: profile, onToggle: { isEnabled in
          var changed = profile
          changed.isEnabled = isEnabled
          lights.schedule.save(changed, for: device)
        }, onEdit: { onEdit(profile) })
      }
      .onDelete { offsets in
        for profile in offsets.map({ device.schedules[$0] }) { lights.schedule.delete(profile, from: device) }
      }
      Button("Add Schedule", systemImage: "plus") { onEdit(ScheduleProfile()) }
    } header: {
      if showsName { Text(device.name) }
    } footer: {
      VStack(alignment: .leading, spacing: 4) {
        if let next = lights.schedule.nextEvent(for: device) {
          Text("Turns \(next.event.turnsOn ? "on" : "off") \(next.date.formatted(.relative(presentation: .named))), \(next.date.formatted(.dateTime.weekday(.wide))) at \(ScheduleProfile.format(next.event.minute)).")
        }
        Text(note)
      }
    }
  }

  private var note: String {
    guard device.family.hasControllerTimers else {
      return "Switches while Glowstrip is running. When it’s closed, you get a notification that switches the strip with one \(Platform.tap.lowercased()), or it catches up the next time you open it."
    }
    guard lights.schedule.appEvents(of: device).isEmpty else {
      return "This controller holds one time to turn on and one to turn off. Glowstrip stores the next ones whenever it’s connected, and takes care of the others with a notification."
    }
    return "The controller keeps these times itself, even when Glowstrip is closed. If it’s unplugged, open Glowstrip near it once to set its clock again."
  }
}

private struct ScheduleRow: View {
  let profile: ScheduleProfile
  var onToggle: (Bool) -> Void
  var onEdit: () -> Void

  var body: some View {
    HStack(spacing: 12) {
      Button(action: onEdit) {
        VStack(alignment: .leading, spacing: 3) {
          if !profile.name.isEmpty {
            Text(profile.name)
              .font(.subheadline.weight(.semibold))
          }
          Text(profile.timeText)
            .font(.title3.weight(.medium).monospacedDigit())
          Text(profile.repeatText + (profile.endsNextDay ? " · until the next day" : ""))
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
      }
      .buttonStyle(.plain)
      .opacity(profile.isEnabled ? 1 : 0.5)
      .accessibilityHint("Edits this schedule")
      Toggle(profile.name.isEmpty ? profile.timeText : profile.name, isOn: Binding(get: { profile.isEnabled }, set: onToggle))
        .labelsHidden()
    }
    .padding(.vertical, 2)
  }
}

/// Edits one time profile.
private struct ScheduleEditor: View {
  let device: LightDevice
  @State var profile: ScheduleProfile
  @Environment(LightController.self) private var lights
  @Environment(\.dismiss) private var dismiss
  @State private var copies: Set<UUID> = []

  private var isNew: Bool { !device.schedules.contains { $0.id == profile.id } }
  private var others: [LightDevice] { lights.devices.filter { $0.id != device.id } }

  var body: some View {
    NavigationStack {
      Form {
        Section {
          TextField("Name", text: $profile.name, prompt: Text("Name, such as Evening"))
            .submitLabel(.done)
        }

        Section {
          Toggle("Turn On", isOn: $profile.turnsOn.animation())
          if profile.turnsOn {
            DatePicker("Time", selection: time($profile.onMinute), displayedComponents: .hourAndMinute)
          }
        }

        Section {
          Toggle("Turn Off", isOn: $profile.turnsOff.animation())
          if profile.turnsOff {
            DatePicker("Time", selection: time($profile.offMinute), displayedComponents: .hourAndMinute)
          }
        } footer: {
          if profile.turnsOn, profile.turnsOff, profile.onMinute == profile.offMinute {
            Text("Choose two different times.")
          } else if profile.endsNextDay {
            Text("Turns off on the next day.")
          }
        }

        Section {
          Toggle(
            "Every Day",
            isOn: Binding(
              get: { profile.weekdays == Weekday.everyDay },
              set: { profile.weekdays = $0 ? Weekday.everyDay : Weekday.weekdays }
            )
          )
          WeekdayPicker(selection: $profile.weekdays)
        } header: {
          Text("Repeat")
        } footer: {
          Text(profile.weekdays.isEmpty ? "Choose at least one day." : profile.repeatText)
        }

        if isNew, !others.isEmpty {
          Section("Also Add To") {
            ForEach(others) { other in
              Toggle(
                other.name,
                isOn: Binding(get: { copies.contains(other.id) }, set: { if $0 { copies.insert(other.id) } else { copies.remove(other.id) } })
              )
            }
          }
        }

        if !isNew {
          Section {
            Button("Delete Schedule", role: .destructive) {
              lights.schedule.delete(profile, from: device)
              dismiss()
            }
            .tint(.red)
          }
        }
      }
      .navigationTitle(isNew ? "New Schedule" : "Edit Schedule")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Cancel") { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button("Save", action: save)
            .disabled(!profile.isValid)
        }
      }
    }
  }

  private func save() {
    profile.name = profile.name.trimmingCharacters(in: .whitespaces)
    for other in others where copies.contains(other.id) { lights.schedule.copy(profile, to: other) }
    lights.schedule.save(profile, for: device)
    dismiss()
  }

  private func time(_ minute: Binding<Int>) -> Binding<Date> {
    Binding(get: { ScheduleProfile.date(for: minute.wrappedValue) }, set: { minute.wrappedValue = ScheduleProfile.minute(of: $0) })
  }
}

/// A row of round day buttons.
private struct WeekdayPicker: View {
  @Binding var selection: Set<Weekday>
  @Environment(\.appAccent) private var accent

  var body: some View {
    HStack(spacing: 6) {
      ForEach(Weekday.ordered) { day in
        let isSelected = selection.contains(day)
        Button {
          if isSelected { selection.remove(day) } else { selection.insert(day) }
        } label: {
          Text(day.shortName)
            .font(.footnote.weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .foregroundStyle(isSelected ? Color.white : Color.secondary)
            .frame(maxWidth: .infinity)
            .frame(height: 40)
            .background(Capsule().fill(isSelected ? accent : Color.white.opacity(0.08)))
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(day.name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
      }
    }
    .sensoryFeedback(.selection, trigger: selection)
    .padding(.vertical, 4)
  }
}
