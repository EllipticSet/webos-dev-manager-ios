import UIKit

/// Tells whether the person closed the app from the app switcher the last time, rather than leaving
/// it in the background, as the system keeps a window's `SceneStorage` in both cases.
///
/// iOS only announces it to an app that is still running. One that was already suspended can't be
/// told from one that the system closed to free up memory, and counts as left in the background.
@MainActor
enum AppClosing {
  private nonisolated static let key = "wasClosedByPerson"

  /// Whether this launch follows one that the person closed.
  private(set) static var wasClosed = false

  static func start() {
    wasClosed = UserDefaults.standard.bool(forKey: key)
    UserDefaults.standard.removeObject(forKey: key)
    NotificationCenter.default.addObserver(
      forName: UIApplication.willTerminateNotification, object: nil, queue: nil
    ) { _ in
      UserDefaults.standard.set(true, forKey: key)
    }
  }
}
