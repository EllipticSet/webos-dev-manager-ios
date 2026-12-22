import SwiftUI

extension GeometryProxy {
  /// The area around the fold to keep clear while iPhone Duo is partially folded, or `nil` when
  /// there's no fold in this view.
  var activeFold: CGRect? {
    guard #available(iOS 27.1, *),
      let fold = reservedRegions(kind: .division).first(where: \.isActive)
    else { return nil }
    let area = CGRect(
      x: fold.frame.minX - fold.margins.leading, y: fold.frame.minY - fold.margins.top,
      width: fold.frame.width + fold.margins.leading + fold.margins.trailing,
      height: fold.frame.height + fold.margins.top + fold.margins.bottom)
    // The system moves a sheet to one side of the fold, which then only touches its edge.
    let isInside = area.isVerticalFold
      ? area.minX > 0 && area.maxX < size.width : area.minY > 0 && area.maxY < size.height
    return isInside ? area : nil
  }
}

extension CGRect {
  /// Whether this fold runs from top to bottom, as when iPhone Duo is held like a book.
  var isVerticalFold: Bool { height > width }
}

extension EdgeInsets {
  /// While iPhone Duo is partially folded, insets that keep a centered panel off the fold: on the
  /// trailing half when it's held like a book, and on the top half, the one that stands up, when it
  /// stands like a laptop. Zero otherwise.
  static func offFold(in proxy: GeometryProxy) -> EdgeInsets {
    guard let fold = proxy.activeFold else { return EdgeInsets() }
    return fold.isVerticalFold
      ? EdgeInsets(top: 0, leading: fold.maxX, bottom: 0, trailing: 0)
      : EdgeInsets(top: 0, leading: 0, bottom: proxy.size.height - fold.minY, trailing: 0)
  }
}

extension EnvironmentValues {
  /// Whether iPhone Duo is partially folded, where system alerts can't be moved to the side of the
  /// fold the app wants them on.
  @Entry var isPartiallyFolded = false
}

extension View {
  /// Tells the views inside, including those in sheets, whether iPhone Duo is partially folded.
  func readsFold() -> some View {
    modifier(FoldReader())
  }
}

private struct FoldReader: ViewModifier {
  @State private var isPartiallyFolded = false

  func body(content: Content) -> some View {
    content
      .environment(\.isPartiallyFolded, isPartiallyFolded)
      .background {
        GeometryReader { proxy in
          Color.clear
            .onChange(of: EdgeInsets.offFold(in: proxy), initial: true) { _, insets in
              isPartiallyFolded = insets != EdgeInsets()
            }
        }
        .ignoresSafeArea()
      }
  }
}
