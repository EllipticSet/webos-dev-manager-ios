import Foundation
import Testing

@testable import Dev_Manager

struct LocalizationTests {
  private static let appBundle = Bundle(for: DeviceStore.self)

  private static func strings(for language: String) throws -> [String: String] {
    let url = try #require(appBundle.url(
      forResource: "Localizable", withExtension: "strings", subdirectory: nil,
      localization: language))
    return try #require(NSDictionary(contentsOf: url) as? [String: String])
  }

  /// The strings that change with a number or the device, with every variant of each. They aren't in
  /// the other file, except for the text that a device without its own variant shows.
  private static func variants(for language: String) throws -> [String: [String]] {
    let url = try #require(appBundle.url(
      forResource: "Localizable", withExtension: "stringsdict", subdirectory: nil,
      localization: language))
    let entries = try #require(NSDictionary(contentsOf: url) as? [String: [String: Any]])
    return entries.mapValues { entry in
      entry.values.compactMap { $0 as? [String: String] }.flatMap { rule in
        // The others, such as NSStringPluralRuleType, describe the rule rather than a variant.
        rule.filter { !$0.key.hasPrefix("NSString") }.values
      }
    }
  }

  private static func expectPlaceholders(in language: String) throws {
    for (key, value) in try strings(for: language) {
      #expect(placeholders(in: key) == placeholders(in: value), "\(key)")
    }
    for (key, values) in try variants(for: language) {
      #expect(!values.isEmpty, "\(key)")
      for value in values {
        #expect(placeholders(in: key) == placeholders(in: value), "\(key)")
      }
    }
  }

  private static func bundle(for language: String) throws -> Bundle {
    let path = try #require(appBundle.path(forResource: language, ofType: "lproj"))
    return try #require(Bundle(path: path))
  }

  /// The placeholders in a format, ignoring their position, which a translation may reorder.
  private static func placeholders(in format: String) -> [String] {
    format.matches(of: /%(?:\d+\$)?(lld|ld|d|@|f)/).map { String($0.output.1) }.sorted()
  }

  @Test func italianIsBundled() throws {
    let italian = try Self.strings(for: "it")
    #expect(italian["Cancel"] == "Annulla")
    #expect(italian["Unknown crash"] == "Crash sconosciuto")
    #expect(italian["Storage.Available"] == "Disponibile")
  }

  /// A translation with other placeholders than its key would show the wrong values or crash.
  @Test func italianKeepsPlaceholders() throws {
    try Self.expectPlaceholders(in: "it")
  }

  @Test func russianIsBundled() throws {
    let russian = try Self.strings(for: "ru")
    #expect(russian["Cancel"] == "Отмена")
    #expect(russian["Unknown crash"] == "Неизвестный сбой")
    #expect(russian["Storage.Available"] == "Доступно")
    #expect(russian["SignIn.Method"] == "Способ")
  }

  @Test func russianKeepsPlaceholders() throws {
    try Self.expectPlaceholders(in: "ru")
  }

  @Test(arguments: [
    (1, "Удалить 1 элемент?"), (3, "Удалить 3 элемента?"), (5, "Удалить 5 элементов?"),
    (11, "Удалить 11 элементов?"), (21, "Удалить 21 элемент?"),
  ])
  func russianPluralsFollowTheNumber(count: Int, expected: String) throws {
    let format = try Self.bundle(for: "ru").localizedString(
      forKey: "Delete %lld Items?", value: nil, table: nil)
    #expect(String(format: format, locale: Locale(identifier: "ru"), count) == expected)
  }

  /// Errors are built outside SwiftUI views, so they're translated only if they use the catalog.
  @Test func errorsAreTranslated() throws {
    let message = try Self.bundle(for: "it").localizedString(
      forKey: "The TV sent an invalid response.", value: nil, table: nil)
    #expect(message == "La TV ha inviato una risposta non valida.")
  }

  @Test func errorsAreTranslatedInRussian() throws {
    let message = try Self.bundle(for: "ru").localizedString(
      forKey: "The TV sent an invalid response.", value: nil, table: nil)
    #expect(message == "Телевизор отправил недопустимый ответ.")
  }
}
