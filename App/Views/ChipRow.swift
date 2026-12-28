import SwiftUI

/// A row of small buttons. On the iPhone it scrolls sideways; on the Mac, where a mouse can't easily do
/// that, it wraps onto more lines.
struct ChipRow<Content: View>: View {
  @ViewBuilder var content: Content

  var body: some View {
    #if os(iOS)
    ScrollView(.horizontal, showsIndicators: false) { content }
      .scrollClipDisabled()
    #else
    content.frame(maxWidth: .infinity, alignment: .leading)
    #endif
  }
}

/// The buttons in a `ChipRow`.
struct ChipStack<Content: View>: View {
  var spacing: CGFloat
  @ViewBuilder var content: Content

  var body: some View {
    #if os(iOS)
    HStack(spacing: spacing) { content }
    #else
    WrappingLayout(spacing: spacing) { content }
    #endif
  }
}

#if os(macOS)
/// Places views next to each other and continues on a new line when one is full.
struct WrappingLayout: Layout {
  var spacing: CGFloat

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    arrange(subviews, width: proposal.width ?? .infinity).size
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    for (view, frame) in zip(subviews, arrange(subviews, width: bounds.width).frames) {
      view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
    }
  }

  private func arrange(_ subviews: Subviews, width: CGFloat) -> (size: CGSize, frames: [CGRect]) {
    var lines: [[(index: Int, size: CGSize)]] = [[]]
    var x: CGFloat = 0
    for (index, view) in subviews.enumerated() {
      let size = view.sizeThatFits(.unspecified)
      if x > 0, x + size.width > width + 0.5 {
        lines.append([])
        x = 0
      }
      lines[lines.count - 1].append((index, size))
      x += size.width + spacing
    }
    var frames = [CGRect](repeating: .zero, count: subviews.count)
    var y: CGFloat = 0
    var widest: CGFloat = 0
    for line in lines where !line.isEmpty {
      let height = line.map(\.size.height).max() ?? 0
      var x: CGFloat = 0
      for item in line {
        frames[item.index] = CGRect(origin: CGPoint(x: x, y: y + (height - item.size.height) / 2), size: item.size)
        x += item.size.width + spacing
      }
      widest = max(widest, x - spacing)
      y += height + spacing
    }
    return (CGSize(width: widest, height: max(y - spacing, 0)), frames)
  }
}
#endif
