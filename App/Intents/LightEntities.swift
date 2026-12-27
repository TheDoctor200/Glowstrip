import AppIntents

/// A strip or a group of strips, to pick in a shortcut.
struct StripsEntity: AppEntity {
  static let typeDisplayRepresentation: TypeDisplayRepresentation = "Strip or Group"
  static let defaultQuery = StripsQuery()

  let id: String
  let name: String
  let isGroup: Bool

  var displayRepresentation: DisplayRepresentation {
    isGroup ? DisplayRepresentation(title: "\(name)", subtitle: "Group") : DisplayRepresentation(title: "\(name)")
  }

  init(_ group: StripGroup) {
    id = "group-\(group.id.uuidString)"
    name = group.name
    isGroup = true
  }

  @MainActor init(_ device: LightDevice) {
    id = "strip-\(device.id.uuidString)"
    name = device.name
    isGroup = false
  }

  @MainActor static func all(in lights: LightController) -> [StripsEntity] {
    lights.groups.filter { !lights.strips(in: $0).isEmpty }.map(StripsEntity.init) + lights.devices.map { StripsEntity($0) }
  }

  @MainActor func strips(in lights: LightController) -> [LightDevice] {
    if isGroup {
      return lights.groups.first { StripsEntity($0).id == id }.map { lights.strips(in: $0) } ?? []
    }
    return lights.devices.filter { StripsEntity($0).id == id }
  }
}

struct StripsQuery: EntityStringQuery {
  @MainActor func entities(for identifiers: [String]) async throws -> [StripsEntity] {
    StripsEntity.all(in: .shared).filter { identifiers.contains($0.id) }
  }

  @MainActor func entities(matching string: String) async throws -> [StripsEntity] {
    StripsEntity.all(in: .shared).filter { $0.name.localizedCaseInsensitiveContains(string) }
  }

  @MainActor func suggestedEntities() async throws -> [StripsEntity] {
    StripsEntity.all(in: .shared)
  }
}

/// An effect to start from a shortcut. Sound effects belong to the Music and Mic tabs.
struct EffectEntity: AppEntity {
  static let typeDisplayRepresentation: TypeDisplayRepresentation = "Effect"
  static let defaultQuery = EffectQuery()

  let id: String
  let name: String
  let category: String

  var displayRepresentation: DisplayRepresentation {
    DisplayRepresentation(title: "\(name)", subtitle: "\(category)")
  }

  init(_ effect: Effect) {
    id = effect.id
    name = effect.name
    category = effect.category.title
  }

  static let all = Effect.library.filter { !$0.isMusic }.map(EffectEntity.init)
}

struct EffectQuery: EntityStringQuery {
  func entities(for identifiers: [String]) async throws -> [EffectEntity] {
    EffectEntity.all.filter { identifiers.contains($0.id) }
  }

  func entities(matching string: String) async throws -> [EffectEntity] {
    EffectEntity.all.filter { $0.name.localizedCaseInsensitiveContains(string) }
  }

  func suggestedEntities() async throws -> [EffectEntity] {
    EffectEntity.all
  }
}

enum LightSwitch: String, AppEnum {
  case on, off

  static let typeDisplayRepresentation: TypeDisplayRepresentation = "State"
  static let caseDisplayRepresentations: [LightSwitch: DisplayRepresentation] = [.on: "On", .off: "Off"]
}

enum LightColor: String, AppEnum {
  case warmWhite, white, daylight, red, orange, amber, yellow, green, mint, turquoise, cyan, blue, indigo, purple, magenta, pink

  static let typeDisplayRepresentation: TypeDisplayRepresentation = "Color"
  static let caseDisplayRepresentations: [LightColor: DisplayRepresentation] = [
    .warmWhite: "Warm White", .white: "White", .daylight: "Daylight", .red: "Red", .orange: "Orange", .amber: "Amber",
    .yellow: "Yellow", .green: "Green", .mint: "Mint", .turquoise: "Turquoise", .cyan: "Cyan", .blue: "Blue",
    .indigo: "Indigo", .purple: "Purple", .magenta: "Magenta", .pink: "Pink",
  ]

  enum Value {
    case kelvin(Double)
    case color(RGB)
  }

  var value: Value {
    switch self {
    case .warmWhite: .kelvin(2700)
    case .white: .kelvin(4000)
    case .daylight: .kelvin(5500)
    case .red: .color(.red)
    case .orange: .color(.orange)
    case .amber: .color(.amber)
    case .yellow: .color(.yellow)
    case .green: .color(.green)
    case .mint: .color(.mint)
    case .turquoise: .color(.teal)
    case .cyan: .color(.cyan)
    case .blue: .color(.blue)
    case .indigo: .color(.indigo)
    case .purple: .color(.purple)
    case .magenta: .color(.magenta)
    case .pink: .color(.pink)
    }
  }
}
