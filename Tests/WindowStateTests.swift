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

  @Test func itemsWithTheSameNameDoNotReplaceEachOther() async throws {
    let center = OperationCenter()
    var log: [String] = []
    for id in ["a", "a", "b", "b"] {
      center.run("Uninstall", itemID: id) { _ in
        try await Task.sleep(for: .milliseconds(10))
        log.append(id)
      }
    }
    #expect(center.pendingCount == 1)
    try await waitUntil { center.activity == nil }
    #expect(log == ["a", "b"])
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

  @Test func windowsTakeTurnsOnTheSameTV() async throws {
    let turns = DeviceTurns()
    let tv = DeviceSetupMode.rooted.makeDevice()
    let windows = (0..<3).map { _ in OperationCenter(turns: turns) }
    windows.forEach { $0.device = tv }
    let other = OperationCenter(turns: turns)
    other.device = DeviceSetupMode.rooted.makeDevice()
    var log: [String] = []
    var isUploadAllowedToEnd = false
    windows[0].run("Upload") { _ in
      log.append("upload starts")
      while !isUploadAllowedToEnd { try await Task.sleep(for: .milliseconds(5)) }
      log.append("upload ends")
    }
    try await waitUntil { log == ["upload starts"] }
    windows[1].run("Canceled") { _ in log.append("canceled") }
    try await waitUntil { windows[1].activity?.status.isEmpty == false }
    windows[2].run("Delete") { _ in log.append("delete") }
    try await waitUntil { windows[2].activity?.status.isEmpty == false }
    // Another TV doesn't wait, and canceling the first in line doesn't hold up the next.
    other.run("Other TV") { _ in log.append("other TV") }
    try await waitUntil { other.activity == nil }
    windows[1].cancel()
    try await waitUntil { windows[1].activity == nil }
    #expect(windows[1].failure == nil)
    isUploadAllowedToEnd = true
    try await waitUntil { windows[2].activity == nil }
    #expect(log == ["upload starts", "other TV", "upload ends", "delete"])
    // The TV is free again.
    windows[1].run("Again") { _ in log.append("again") }
    try await waitUntil { log.last == "again" }
  }

  @Test func cleanUpAlwaysRunsOnce() async throws {
    let turns = DeviceTurns()
    let tv = DeviceSetupMode.rooted.makeDevice()
    let (first, second) = (OperationCenter(turns: turns), OperationCenter(turns: turns))
    first.device = tv
    second.device = tv
    var log: [String] = []
    first.run("Slow") { _ in try await Task.sleep(for: .seconds(60)) } cleanUp: { log.append("slow") }
    first.run("Slow") { _ in } cleanUp: { log.append("repeated") }
    #expect(log == ["repeated"])
    // Canceled while it waits for the other window, so it never starts.
    second.run("Waiting") { _ in log.append("started") } cleanUp: { log.append("waiting") }
    try await waitUntil { second.activity?.status.isEmpty == false }
    second.cancel()
    try await waitUntil { second.activity == nil }
    #expect(log == ["repeated", "waiting"])
    first.cancel()
    try await waitUntil { first.activity == nil }
    second.run("Failing") { _ in throw DeviceError.invalidResponse } cleanUp: { log.append("failing") }
    second.run("Done") { _ in log.append("done") } cleanUp: { log.append("done cleaned") }
    try await waitUntil { second.activity == nil }
    #expect(log == ["repeated", "waiting", "slow", "failing", "done", "done cleaned"])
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
