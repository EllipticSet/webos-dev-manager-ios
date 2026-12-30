import Foundation
import Observation
import UIKit

/// Runs one window's long operations one after the other, and shows their progress and failures.
/// The app stays usable meanwhile, so an operation started during another waits for its turn, also
/// when the other is on the same TV in another window.
@MainActor
@Observable
final class OperationCenter {
  struct Activity: Identifiable {
    var id = UUID()
    var title: String
    /// The TV it's for, which may not be the one the window shows anymore.
    var device: Device?
    /// What it works on, such as an app's ID, since different items can have the same name.
    var itemID: String?
    var status: String = ""
    var fraction: Double?
  }

  struct Failure: Identifiable {
    var id = UUID()
    var title: String
    var message: String
  }

  private struct Pending {
    var title: String
    var itemID: String?
    var device: Device?
    var continuesInBackground: Bool
    var operation: (@escaping Progress) async throws -> Void
    var cleanUp: () -> Void
  }

  /// The TV the window shows, which the operations started from now on are for.
  @ObservationIgnored var device: Device?
  private(set) var activity: Activity?
  private var pending: [Pending] = []
  private var shownFailure: Failure?
  private var waitingFailures: [Failure] = []
  private var task: Task<Void, Never>?
  private var interruption: String?
  private let turns: DeviceTurns

  init(turns: DeviceTurns? = nil) {
    self.turns = turns ?? .shared
  }

  typealias Progress = @Sendable (Double?, String) -> Void

  var pendingCount: Int { pending.count }

  /// The failure to show. Others wait until it's dismissed, by setting it to nil.
  var failure: Failure? {
    get { shownFailure }
    set {
      if let newValue {
        if shownFailure == nil { shownFailure = newValue } else { waitingFailures.append(newValue) }
      } else {
        shownFailure = nil
        guard !waitingFailures.isEmpty else { return }
        Task {
          // An alert presented while another is still closing is dropped.
          try? await Task.sleep(for: .seconds(0.6))
          if shownFailure == nil, !waitingFailures.isEmpty { shownFailure = waitingFailures.removeFirst() }
        }
      }
    }
  }

  /// - Parameters:
  ///   - itemID: Identifies the item named in the title, if others can have the same name.
  ///   - continuesInBackground: Whether it's long enough to ask iOS to let it finish after the app
  ///     leaves the screen.
  ///   - allowsRepeats: Whether it can wait behind another with the same title, item and TV. Otherwise a second
  ///     tap on the same button does nothing.
  ///   - cleanUp: Releases what was set aside for the operation before calling this. It always runs once,
  ///     also when the operation is canceled before its turn or does nothing.
  func run(
    _ title: LocalizedStringResource, itemID: String? = nil, continuesInBackground: Bool = false,
    allowsRepeats: Bool = false,
    operation: @escaping (@escaping Progress) async throws -> Void,
    cleanUp: @escaping () -> Void = {}
  ) {
    let title = String(localized: title)
    let isRunning = activity.map {
      $0.title == title && $0.itemID == itemID && $0.device?.id == device?.id
    } ?? false
    let isWaiting = pending.contains {
      $0.title == title && $0.itemID == itemID && $0.device?.id == device?.id
    }
    guard allowsRepeats || !(isRunning || isWaiting) else { return cleanUp() }
    pending.append(
      Pending(
        title: title, itemID: itemID, device: device, continuesInBackground: continuesInBackground,
        operation: operation, cleanUp: cleanUp))
    startNext()
  }

  func cancel() {
    task?.cancel()
  }

  private func startNext() {
    guard activity == nil, !pending.isEmpty else { return }
    let next = pending.removeFirst()
    let activity = Activity(title: next.title, device: next.device, itemID: next.itemID)
    let id = activity.id
    self.activity = activity
    interruption = nil

    task = Task {
      do {
        if let device = next.device {
          try await turns.begin(on: device.id) {
            self.activity?.status = String(localized: "Waiting for another operation on the same TV…")
          }
          self.activity?.status = ""
        }
        await perform(next, id: id)
        if let device = next.device { turns.end(on: device.id) }
      } catch {
        // Canceled while waiting, so there's nothing to report or to hand over.
      }
      next.cleanUp()
      self.activity = nil
      startNext()
    }
  }

  private func perform(_ next: Pending, id: Activity.ID) async {
    guard !Task.isCancelled else { return }
    // iOS only grants a short time, so an operation it can't finish fails with a clear reason.
    let background = BackgroundTime()
    background.begin { [weak self] in
      self?.interrupt(String(localized: "iOS stopped the operation because the app was in the background. Keep the app open until it finishes."))
    }
    var continued: ContinuedProcessing?
    if next.continuesInBackground {
      continued = ContinuedProcessing(
        title: next.title,
        onStart: { background.end() },
        onExpiration: { [weak self] in
          self?.interrupt(String(localized: "The operation was stopped while the app was in the background. Start it again to finish it."))
        })
    }

    let progress: Progress = { [continued] fraction, status in
      Task { @MainActor in
        guard self.activity?.id == id else { return }
        self.activity?.fraction = fraction
        self.activity?.status = status
        continued?.update(fraction: fraction, status: status)
      }
    }
    var succeeded = false
    do {
      try await next.operation(progress)
      succeeded = true
    } catch {
      if let interruption {
        failure = Failure(title: next.title, message: interruption)
      } else if !(error is CancellationError), !Task.isCancelled {
        failure = Failure(title: next.title, message: DeviceError.message(for: error))
      }
    }
    continued?.finish(success: succeeded)
    background.end()
  }

  private func interrupt(_ reason: String) {
    interruption = reason
    cancel()
  }
}

/// The extra time iOS grants to finish work after the app leaves the screen.
@MainActor
private final class BackgroundTime {
  private var identifier = UIBackgroundTaskIdentifier.invalid

  func begin(onExpiration: @escaping @MainActor () -> Void) {
    identifier = UIApplication.shared.beginBackgroundTask(withName: "Device operation") { [weak self] in
      MainActor.assumeIsolated {
        onExpiration()
        self?.end()
      }
    }
  }

  func end() {
    guard identifier != .invalid else { return }
    UIApplication.shared.endBackgroundTask(identifier)
    identifier = .invalid
  }
}
