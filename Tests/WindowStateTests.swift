import Foundation
import SwiftUI
import Testing
import UIKit

@testable import Dev_Manager

@MainActor
struct OperationCenterTests {
  private func waitUntil(_ condition: () -> Bool) async throws {
    for _ in 0..<200 where !condition() { try await Task.sleep(for: .milliseconds(10)) }
    try #require(condition())
  }

  @Test func operationsRunOneAfterTheOther() async throws {
    let center = OperationCenter()
    var log: [String] = []
    center.run("First") { _ in
      log.append("first starts")
      try await Task.sleep(for: .milliseconds(30))
      log.append("first ends")
    }
    center.run("Second") { _ in log.append("second") }
    #expect(center.pendingCount == 1)
    try await waitUntil { center.activity == nil }
    #expect(log == ["first starts", "first ends", "second"])
  }

  @Test func aSecondTapDoesNothingUnlessRepeatsAreAllowed() async throws {
    let center = OperationCenter()
    var count = 0
    center.run("Install") { _ in try await Task.sleep(for: .milliseconds(30)); count += 1 }
    center.run("Install") { _ in count += 1 }
    #expect(center.pendingCount == 0)
    center.run("Install", allowsRepeats: true) { _ in count += 1 }
    #expect(center.pendingCount == 1)
    try await waitUntil { center.activity == nil }
    #expect(count == 2)
  }

  @Test func theSameOperationCanRunOnTwoTVs() async throws {
    let center = OperationCenter()
    var count = 0
    center.device = DeviceSetupMode.rooted.makeDevice()
    center.run("Install") { _ in try await Task.sleep(for: .milliseconds(30)); count += 1 }
    center.device = DeviceSetupMode.rooted.makeDevice()
    center.run("Install") { _ in count += 1 }
    #expect(center.pendingCount == 1)
    try await waitUntil { center.activity == nil }
    #expect(count == 2)
  }

  @Test func cancelingShowsNoFailureAndGoesOnToTheNext() async throws {
    let center = OperationCenter()
    var didRunNext = false
    center.run("Slow") { _ in try await Task.sleep(for: .seconds(60)) }
    center.run("Next") { _ in didRunNext = true }
    await Task.yield()
    center.cancel()
    try await waitUntil { didRunNext }
    #expect(center.failure == nil)
  }

  @Test func aFailureWaitsForThePreviousOneToBeDismissed() {
    let center = OperationCenter()
    center.failure = .init(title: "A", message: "")
    center.failure = .init(title: "B", message: "")
    #expect(center.failure?.title == "A")
  }
}

@MainActor
struct AppNavigatorTests {
  @Test func menuScreensOpenInTheSidebarOrInASheet() {
    let navigator = AppNavigator()
    navigator.open(.settings)
    #expect(navigator.sheet == .settings)
    #expect(navigator.tab == .apps)
    navigator.sheet = nil
    navigator.usesSidebar = true
    navigator.open(.settings)
    #expect(navigator.sheet == nil)
    #expect(navigator.tab == .settings)
  }

  @Test func changingTVLeavesItsScreensButPinningTheFirstDoesNot() {
    let navigator = AppNavigator()
    navigator.filesPath = [.folder("/media")]
    navigator.pin(UUID())
    #expect(navigator.filesPath == [.folder("/media")])
    navigator.pin(UUID())
    #expect(navigator.filesPath.isEmpty)
  }

  @Test func commandsGoToTheirScreenAndDoNotOutliveIt() {
    let navigator = AppNavigator()
    navigator.perform(.newFolder)
    #expect(navigator.tab == .files)
    #expect(navigator.command == .newFolder)
    navigator.tab = .info
    #expect(navigator.command == nil)
  }
}

@MainActor
struct AccentContrastTests {
  @Test(arguments: AccentChoice.allCases.filter { $0 != .custom }, [UIUserInterfaceStyle.light, .dark])
  func labelsAreReadableOnTheAccent(choice: AccentChoice, style: UIUserInterfaceStyle) {
    let traits = UITraitCollection(userInterfaceStyle: style)
    let accent = AppSettings().color(for: choice)
    let luminances = [accent, AppSettings.label(on: accent)]
      .map { UIColor($0).resolvedColor(with: traits).relativeLuminance }.sorted()
    #expect((luminances[1] + 0.05) / (luminances[0] + 0.05) >= 4.5)
    if style == .light {
      #expect(1.05 / (UIColor(accent).resolvedColor(with: traits).relativeLuminance + 0.05) >= 4.5)
    }
  }
}

struct TemporaryFilesTests {
  @Test func recognizesItsOwnCopies() throws {
    let copy = try TemporaryFiles.makeURL(named: "a.ipk")
    defer { TemporaryFiles.remove(copy) }
    #expect(TemporaryFiles.contains(copy))
    #expect(!TemporaryFiles.contains(URL(filePath: "/var/mobile/a.ipk")))
  }
}
