import Observation
import SwiftUI

enum AccentChoice: String, CaseIterable, Identifiable {
  case lgRed, blue, indigo, purple, pink, orange, green, teal, custom

  var id: Self { self }

  var title: String {
    switch self {
    case .lgRed: String(localized: "LG Red")
    case .blue: String(localized: "Blue")
    case .indigo: String(localized: "Indigo")
    case .purple: String(localized: "Purple")
    case .pink: String(localized: "Pink")
    case .orange: String(localized: "Orange")
    case .green: String(localized: "Green")
    case .teal: String(localized: "Teal")
    case .custom: String(localized: "Custom")
    }
  }
}

@MainActor
@Observable
final class AppSettings {
  var accentChoice: AccentChoice {
    didSet { UserDefaults.standard.set(accentChoice.rawValue, forKey: Self.choiceKey) }
  }
  var customAccentHex: String {
    didSet { UserDefaults.standard.set(customAccentHex, forKey: Self.customKey) }
  }

  /// In points. The Dynamic Type sizes would leave too few columns for most commands' output.
  var terminalFontSize: Double {
    didSet { UserDefaults.standard.set(terminalFontSize, forKey: Self.terminalFontSizeKey) }
  }

  static let terminalFontSizes = 9.0...28.0
  private static let terminalFontSizeKey = "terminalFontSize"
  private static let choiceKey = "accentChoice"
  private static let customKey = "customAccent"

  init() {
    let stored = UserDefaults.standard.string(forKey: Self.choiceKey)
    accentChoice = stored.flatMap(AccentChoice.init(rawValue:)) ?? .lgRed
    customAccentHex = UserDefaults.standard.string(forKey: Self.customKey) ?? "A50034"
    let fontSize = UserDefaults.standard.double(forKey: Self.terminalFontSizeKey)
    terminalFontSize = Self.terminalFontSizes.contains(fontSize) ? fontSize : 14
  }

  var accent: Color { color(for: accentChoice) }

  /// For text and symbols on the accent color.
  var onAccent: Color { Self.label(on: accent) }

  /// White, or black on a color too light for white text to have a contrast of 4.5:1.
  static func label(on background: Color) -> Color {
    let background = UIColor(background)
    return Color(
      uiColor: UIColor { traits in
        1.05 / (background.resolvedColor(with: traits).relativeLuminance + 0.05) >= 4.5
          ? .white : .black
      })
  }

  /// In light mode, darker versions of the system colors, most of which are too light to read as
  /// text on white, or under white text.
  func color(for choice: AccentChoice) -> Color {
    switch choice {
    case .lgRed: Color("AccentColor")
    case .blue: Color(light: "0066CC", dark: .systemBlue)
    case .indigo: Color(light: "5147D9", dark: .systemIndigo)
    case .purple: Color(light: "9333C4", dark: .systemPurple)
    case .pink: Color(light: "CC1A50", dark: .systemPink)
    case .orange: Color(light: "B34A00", dark: .systemOrange)
    case .green: Color(light: "1B7F37", dark: .systemGreen)
    case .teal: Color(light: "00747F", dark: .systemTeal)
    case .custom: Color(hex: customAccentHex) ?? Color("AccentColor")
    }
  }

  /// The custom color, for a `ColorPicker`. Choosing one also selects it.
  var customAccent: Color {
    get { Color(hex: customAccentHex) ?? Color("AccentColor") }
    set {
      customAccentHex = newValue.hexString
      accentChoice = .custom
    }
  }
}

extension UIColor {
  /// As defined by WCAG, from 0 for black to 1 for white.
  var relativeLuminance: Double {
    var red: CGFloat = 0
    var green: CGFloat = 0
    var blue: CGFloat = 0
    getRed(&red, green: &green, blue: &blue, alpha: nil)
    let linear = { (value: CGFloat) -> Double in
      let value = Double(min(max(value, 0), 1))
      return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
    }
    return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
  }
}

extension View {
  /// The style of a screen's main button, with a label that's readable on any accent color.
  func prominentButton() -> some View {
    modifier(ProminentButton())
  }
}

private struct ProminentButton: ViewModifier {
  @Environment(AppSettings.self) private var settings

  func body(content: Content) -> some View {
    content
      .buttonStyle(.borderedProminent)
      .foregroundStyle(settings.onAccent)
  }
}

extension Color {
  fileprivate init(light hex: String, dark: UIColor) {
    let light = UIColor(Color(hex: hex) ?? .accentColor)
    self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? dark : light })
  }

  init?(hex: String) {
    guard hex.count == 6, let value = UInt32(hex, radix: 16) else { return nil }
    self.init(
      red: Double(value >> 16 & 0xFF) / 255,
      green: Double(value >> 8 & 0xFF) / 255,
      blue: Double(value & 0xFF) / 255)
  }

  var hexString: String {
    var red: CGFloat = 0
    var green: CGFloat = 0
    var blue: CGFloat = 0
    UIColor(self).getRed(&red, green: &green, blue: &blue, alpha: nil)
    let clamp = { (value: CGFloat) in Int((min(max(value, 0), 1) * 255).rounded()) }
    return String(format: "%02X%02X%02X", clamp(red), clamp(green), clamp(blue))
  }
}
