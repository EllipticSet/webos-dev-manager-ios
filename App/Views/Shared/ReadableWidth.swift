import SwiftUI

extension View {
  /// Keeps a form or list narrow enough to read across in a wide window, centered, while it still
  /// scrolls from edge to edge.
  ///
  /// - Parameter isColumn: Whether the view is a narrow column beside another one.
  func readableWidth(_ maximum: CGFloat = 720, isColumn: Bool = false) -> some View {
    modifier(ReadableWidth(maximum: maximum, isColumn: isColumn))
  }
}

private struct ReadableWidth: ViewModifier {
  var maximum: CGFloat
  var isColumn: Bool
  @Environment(\.horizontalSizeClass) private var sizeClass
  @State private var size = Size()

  private struct Size: Equatable {
    var width: CGFloat = 0
    var leading: CGFloat = 0
    var trailing: CGFloat = 0
  }

  func body(content: Content) -> some View {
    content
      .contentMargins(.leading, margin.map { $0 + size.leading }, for: .scrollContent)
      .contentMargins(.trailing, margin.map { $0 + size.trailing }, for: .scrollContent)
      .onGeometryChange(for: Size.self) { proxy in
        Size(
          width: proxy.size.width, leading: proxy.safeAreaInsets.leading,
          trailing: proxy.safeAreaInsets.trailing)
      } action: { size = $0 }
  }

  /// In a regular width there's always a margin, as the system leaves it out on the sides that
  /// aren't at the window's edge. The safe area is added to it because a list goes on under the
  /// sidebar, and measures its margins from there.
  private var margin: CGFloat? {
    let centered = (size.width - maximum) / 2
    guard sizeClass == .regular else { return centered > 20 ? centered : nil }
    return isColumn ? 20 : max(centered, 20)
  }
}
