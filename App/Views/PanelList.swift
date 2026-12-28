import SwiftUI

/// A list of settings. On the Mac that's a form, which has room for the explanations below each section.
struct PanelList<Content: View>: View {
  @ViewBuilder var content: Content

  var body: some View {
    #if os(iOS)
    List { content }
    #else
    Form { content }
    #endif
  }
}

extension ToolbarItemPlacement {
  /// The other end from Done.
  static var sheetLeading: ToolbarItemPlacement {
    #if os(iOS)
    .topBarLeading
    #else
    .automatic
    #endif
  }
}

/// An explanation at the end of a list's section. The Mac cuts off footers in lists, so there it's a row.
struct ListNote: View {
  enum Place { case row, footer }
  var place: Place
  var text: String

  init(_ place: Place, _ text: String) {
    self.place = place
    self.text = text
  }

  var body: some View {
    #if os(iOS)
    if place == .footer { Text(text) }
    #else
    if place == .row {
      Text(text)
        .font(.caption)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, 6)
        .listRowSeparator(.hidden)
        .moveDisabled(true)
    }
    #endif
  }
}
