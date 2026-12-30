import Foundation
import Testing

@testable import Dev_Manager

struct TVAddressTests {
  @Test(arguments: [
    ("192.168.1.50", "192.168.1.50"),
    (" lgwebostv.local ", "lgwebostv.local"),
    ("lgwebostv.local.", "lgwebostv.local"),
    ("http://tv.lan/", "tv.lan"),
    ("fe80::1", "fe80::1"),
    ("", ""),
  ])
  func normalizes(text: String, expected: String) {
    #expect(TVAddress.normalized(text) == expected)
  }

  @Test func looksUpHostnames() async throws {
    #expect(try await TVAddress.ipAddress(for: "192.168.1.50") == "192.168.1.50")
    #expect(try await TVAddress.ipAddress(for: "localhost") == "127.0.0.1")
  }

  @Test func reportsUnknownHostnames() async {
    await #expect(throws: DeviceError.self) {
      try await TVAddress.ipAddress(for: "missing-tv.invalid")
    }
  }
}
