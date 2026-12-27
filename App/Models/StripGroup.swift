import Foundation

/// A named group of strips, such as the ones in one room.
struct StripGroup: Codable, Identifiable, Hashable, Sendable {
  var id = UUID()
  var name: String
}

/// Which group a strip is in.
struct StripPlace: Equatable, Sendable {
  var strip: UUID
  var group: UUID?
}

/// A line of the Organize screen: the title of a group, or a strip that belongs to the title above it.
/// Dragging a strip below another title moves it to that group.
enum OrganizerRow: Identifiable, Hashable, Sendable {
  /// `nil` is the title above the strips without a group.
  case title(UUID?)
  case strip(UUID)

  var id: String {
    switch self {
    case let .title(id): "title-\(id?.uuidString ?? "none")"
    case let .strip(id): "strip-\(id.uuidString)"
    }
  }

  /// Reads the groups off the order of the rows. Strips above the first title belong to it.
  static func places(in rows: [OrganizerRow]) -> [StripPlace] {
    var group = rows.lazy.compactMap { row -> UUID?? in
      if case let .title(id) = row { .some(id) } else { nil }
    }.first ?? nil
    return rows.compactMap { row in
      switch row {
      case let .title(id):
        group = id
        return nil
      case let .strip(id):
        return StripPlace(strip: id, group: group)
      }
    }
  }
}
