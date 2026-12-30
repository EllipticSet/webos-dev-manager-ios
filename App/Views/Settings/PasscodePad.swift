import SwiftUI

/// Progress dots and a number pad for entering a passcode, between a header and a footer. Where
/// there's little height, such as in landscape, the pad moves beside the rest. While iPhone Duo is
/// partially folded, everything stays off the fold. Content that still doesn't fit, such as with
/// large text, scrolls.
struct PasscodePad<Header: View, Footer: View>: View {
  @Binding var entered: String
  var isDisabled = false
  var onComplete: (String) -> Void
  @ViewBuilder var header: Header
  @ViewBuilder var footer: Footer

  @Environment(\.verticalSizeClass) private var verticalSizeClass

  var body: some View {
    GeometryReader { proxy in
      let fold = proxy.activeFold
      ScrollView {
        if let fold, !fold.isVerticalFold {
          splitContent(around: fold, height: proxy.size.height)
        } else {
          content
            .padding()
            .padding(centeringInsets(for: proxy.safeAreaInsets))
            .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            .padding(.leading, fold?.maxX ?? 0)
        }
      }
      .scrollBounceBehavior(.basedOnSize)
      .animation(.smooth, value: fold)
    }
  }

  /// In landscape, evens out the safe area so the content is centered on the display. Its insets
  /// differ from side to side, most of all on iPhone Duo's outer display, where the camera and the
  /// vertical bar take up only one edge.
  private func centeringInsets(for safeArea: EdgeInsets) -> EdgeInsets {
    guard verticalSizeClass == .compact else { return EdgeInsets() }
    return EdgeInsets(
      top: max(0, safeArea.bottom - safeArea.top),
      leading: max(0, safeArea.trailing - safeArea.leading),
      bottom: 0,
      trailing: max(0, safeArea.leading - safeArea.trailing))
  }

  /// For iPhone Duo standing like a laptop: the keys on the half that lies flat, and the rest on the
  /// one that stands up.
  private func splitContent(around fold: CGRect, height: CGFloat) -> some View {
    VStack(spacing: 0) {
      VStack(spacing: 20) {
        header
        dots
        footer
      }
      .padding()
      .frame(maxWidth: .infinity, minHeight: fold.minY)
      PasscodeKeys(
        entered: $entered, isDisabled: isDisabled, keySize: 60, spacing: 12, onComplete: onComplete)
        .frame(maxWidth: .infinity, minHeight: height - fold.maxY)
        .padding(.top, fold.height)
    }
  }

  @ViewBuilder
  private var content: some View {
    if verticalSizeClass == .compact {
      HStack(spacing: 32) {
        VStack(spacing: 20) {
          header
          dots
          footer
        }
        // As wide as the keys, so the two halves are balanced around the center.
        .frame(maxWidth: 224)
        PasscodeKeys(
          entered: $entered, isDisabled: isDisabled, keySize: 60, spacing: 12,
          onComplete: onComplete)
      }
      // Keeps the column as tall as the keys, instead of stretching over the whole display.
      .fixedSize(horizontal: false, vertical: true)
    } else {
      VStack(spacing: 24) {
        header
        dots
          .padding(.bottom, 4)
        PasscodeKeys(
          entered: $entered, isDisabled: isDisabled, keySize: 76, spacing: 14,
          onComplete: onComplete)
        footer
      }
    }
  }

  private var dots: some View {
    HStack(spacing: 16) {
      ForEach(0..<PasscodeRecord.length, id: \.self) { index in
        Circle()
          .fill(index < entered.count ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary))
          .frame(width: 14, height: 14)
      }
    }
    .accessibilityElement()
    .accessibilityLabel("\(entered.count) of \(PasscodeRecord.length) digits entered")
  }
}

private struct PasscodeKeys: View {
  @Binding var entered: String
  var isDisabled: Bool
  var keySize: CGFloat
  var spacing: CGFloat
  var onComplete: (String) -> Void

  private let rows = [["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"]]

  var body: some View {
    VStack(spacing: spacing) {
      ForEach(rows, id: \.self) { row in
        HStack(spacing: 22) {
          ForEach(row, id: \.self) { digit in key(digit) }
        }
      }
      HStack(spacing: 22) {
        Color.clear.frame(width: keySize, height: keySize)
        key("0")
        Button("Delete", systemImage: "delete.left") {
          if !entered.isEmpty { entered.removeLast() }
        }
        .labelStyle(.iconOnly)
        .font(.title2)
        .frame(width: keySize, height: keySize)
        .contentShape(.circle)
        .keyboardShortcut(.delete, modifiers: [])
        .disabled(entered.isEmpty)
      }
    }
    .disabled(isDisabled)
    .opacity(isDisabled ? 0.4 : 1)
  }

  private func key(_ digit: String) -> some View {
    Button {
      guard entered.count < PasscodeRecord.length else { return }
      entered.append(digit)
      if entered.count == PasscodeRecord.length { onComplete(entered) }
    } label: {
      Text(digit)
        .font(.title.weight(.medium))
        .foregroundStyle(.primary)
        .frame(width: keySize, height: keySize)
        .background(.quaternary, in: .circle)
    }
    .buttonStyle(.plain)
    // Lets a hardware keyboard, common on iPad, type the passcode.
    .keyboardShortcut(KeyEquivalent(Character(digit)), modifiers: [])
  }
}
