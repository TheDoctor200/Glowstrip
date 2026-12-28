import SwiftUI

// The screens shared with the iPhone app use a few names that only exist there. These are their
// counterparts on the Mac.

extension ToolbarItemPlacement {
  static var topBarLeading: ToolbarItemPlacement { .navigation }
  static var topBarTrailing: ToolbarItemPlacement { .primaryAction }
}

enum TitleDisplayMode {
  case inline
}

extension View {
  /// Titles on the Mac are always in the title bar.
  func navigationBarTitleDisplayMode(_ mode: TitleDisplayMode) -> some View { self }
}
