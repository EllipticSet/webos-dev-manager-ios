import UIKit

/// Keeps the row of keys above Terminal's keyboard off the fold while iPhone Duo is held like a
/// book, as the system's keyboard does with its own. SwiftTerm lays the row out without regard to
/// the fold and can't be subclassed, so this sits inside the row and moves its keys afterwards.
final class FoldedTerminalKeys: UIView {
  /// The arrows, the touch switch and the keyboard switch, which SwiftTerm aligns to the right.
  private static let trailingKeyCount = 6
  private static let spacing: CGFloat = 4

  private let marker = Marker()

  static func add(to row: UIView) {
    let view = FoldedTerminalKeys(frame: row.bounds)
    view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    view.isUserInteractionEnabled = false
    row.addSubview(view)
    view.marker.onRemoval = { [weak view] in view?.setNeedsLayout() }
  }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    setNeedsLayout()
  }

  /// UIKit calls this again when the fold changes, because it asks for the reserved regions.
  override func layoutSubviews() {
    super.layoutSubviews()
    guard let row = superview else { return }
    let keys = row.subviews.filter { $0 is UIButton }
    guard keys.count > Self.trailingKeyCount else { return }
    if marker.superview !== keys[0] { keys[0].addSubview(marker) }
    let end = (keys.suffix(Self.trailingKeyCount).map(\.frame.minX).min() ?? row.bounds.width) - Self.spacing
    let fold = verticalFold
    var x: CGFloat = 2
    for key in keys.dropLast(Self.trailingKeyCount) {
      if let fold, x < fold.maxX, x + key.frame.width > fold.minX { x = fold.maxX }
      key.frame.origin.x = x
      x += key.frame.width + Self.spacing
      // The last ones are function keys, which SwiftTerm also leaves out when there's no room.
      key.isHidden = key.frame.maxX > end
    }
  }

  private var verticalFold: CGRect? {
    guard #available(iOS 27.1, *) else { return nil }
    let fold = reservedRegions(kind: .division).first(where: \.isActive)?.frame
    return fold.flatMap { $0.isVerticalFold ? $0 : nil }
  }

  /// Sits in a key to tell when SwiftTerm replaces the keys, which it does without laying out the
  /// views beside them.
  private final class Marker: UIView {
    var onRemoval: (() -> Void)?

    init() {
      super.init(frame: .zero)
      isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func didMoveToWindow() {
      super.didMoveToWindow()
      if window == nil { onRemoval?() }
    }
  }
}
