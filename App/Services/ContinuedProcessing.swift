import BackgroundTasks
import Foundation

/// Asks iOS to let an operation the person started finish after the app leaves the screen, with its
/// progress in a Live Activity. iOS can refuse, and then only the usual short time is left.
@MainActor
final class ContinuedProcessing {
  private let title: String
  private var task: BGContinuedProcessingTask?
  private var isFinished = false
  private var lastFraction: Double?
  private var lastStatus = ""

  init(title: String, onStart: @escaping () -> Void, onExpiration: @escaping () -> Void) {
    self.title = title
    // Matches the wildcard in Info.plist's BGTaskSchedulerPermittedIdentifiers.
    guard let bundleID = Bundle.main.bundleIdentifier else { return }
    let identifier = "\(bundleID).operation.\(UUID().uuidString)"
    let isRegistered = BGTaskScheduler.shared.register(
      forTaskWithIdentifier: identifier, using: .main
    ) { [weak self] task in
      MainActor.assumeIsolated {
        guard let self, !self.isFinished, let task = task as? BGContinuedProcessingTask else {
          task.setTaskCompleted(success: true)
          return
        }
        self.task = task
        task.progress.totalUnitCount = 100
        task.expirationHandler = {
          Task { @MainActor in onExpiration() }
        }
        onStart()
        self.update(fraction: self.lastFraction, status: self.lastStatus)
      }
    }
    guard isRegistered else { return }
    let request = BGContinuedProcessingTaskRequest(identifier: identifier, title: title, subtitle: "")
    // An operation that starts now has no use for a task that starts later.
    request.strategy = .fail
    try? BGTaskScheduler.shared.submit(request)
  }

  func update(fraction: Double?, status: String) {
    lastFraction = fraction
    lastStatus = status
    guard let task else { return }
    if let fraction {
      task.progress.completedUnitCount = Int64((min(max(fraction, 0), 1) * 100).rounded())
    }
    if task.subtitle != status { task.updateTitle(title, subtitle: status) }
  }

  func finish(success: Bool) {
    isFinished = true
    task?.setTaskCompleted(success: success)
    task = nil
  }
}
