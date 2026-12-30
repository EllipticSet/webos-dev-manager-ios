import SwiftUI

/// A list with the details of what's chosen beside it, or only the list. While iPhone Duo is held
/// like a book, each has its own half, so that nothing crosses the fold.
struct ListDetailColumns<ListContent: View, Detail: View>: View {
  var showsDetail: Bool
  var listWidth: CGFloat
  @ViewBuilder var list: ListContent
  @ViewBuilder var detail: Detail

  @State private var fold: CGRect?

  private var maximumListWidth: CGFloat? {
    guard showsDetail else { return .infinity }
    return fold == nil ? listWidth : nil
  }

  var body: some View {
    HStack(spacing: 0) {
      list
        // A set width at the fold, as the columns would otherwise split the space evenly.
        .frame(width: showsDetail ? fold?.minX : nil)
        .frame(maxWidth: maximumListWidth)
      if showsDetail {
        Divider()
          .frame(width: fold?.width)
          .ignoresSafeArea()
        detail
          .frame(maxWidth: .infinity, maxHeight: .infinity)
      }
    }
    .background(Color(.systemGroupedBackground))
    .onVerticalFoldChange { fold = $0 }
  }
}

extension View {
  /// Reports the area to keep clear in this view while iPhone Duo is held like a book, or nil.
  func onVerticalFoldChange(_ action: @escaping (CGRect?) -> Void) -> some View {
    background {
      GeometryReader { proxy in
        Color.clear.onChange(of: proxy.activeFold, initial: true) { _, area in
          action(area.flatMap { $0.isVerticalFold ? $0 : nil })
        }
      }
    }
  }

  /// Reports whether there's room for details beside a list: in a wide view, or across the two
  /// halves of iPhone Duo held like a book.
  func onDetailFitChange(_ action: @escaping (Bool) -> Void) -> some View {
    background {
      GeometryReader { proxy in
        let isWide = proxy.size.width >= 860
        let hasVerticalFold = proxy.activeFold?.isVerticalFold == true
        Color.clear.onChange(of: isWide || hasVerticalFold, initial: true) { _, fits in
          action(fits)
        }
      }
    }
  }
}
