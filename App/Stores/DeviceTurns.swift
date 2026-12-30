import Foundation

/// Lets one operation at a time work on a TV, whichever window started it. Two at once could undo
/// each other, such as an upload that puts back a file just deleted.
@MainActor
final class DeviceTurns {
  static let shared = DeviceTurns()

  private struct Waiter {
    var id: UUID
    var continuation: CheckedContinuation<Void, Error>
  }

  private var busy: Set<Device.ID> = []
  private var waiting: [Device.ID: [Waiter]] = [:]

  /// Waits for the TV to be free and takes it, until `end`. Throws if the task is canceled first.
  func begin(on device: Device.ID, onWait: () -> Void) async throws {
    if busy.insert(device).inserted { return }
    onWait()
    let id = UUID()
    try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
        if Task.isCancelled {
          continuation.resume(throwing: CancellationError())
        } else {
          waiting[device, default: []].append(Waiter(id: id, continuation: continuation))
        }
      }
    } onCancel: {
      Task { @MainActor in self.giveUp(id, on: device) }
    }
  }

  /// Hands the TV to the operation that has waited longest, if any.
  func end(on device: Device.ID) {
    guard var queue = waiting[device], !queue.isEmpty else {
      busy.remove(device)
      return
    }
    let next = queue.removeFirst()
    waiting[device] = queue.isEmpty ? nil : queue
    next.continuation.resume()
  }

  private func giveUp(_ id: UUID, on device: Device.ID) {
    // Not there anymore if its turn came at the same moment.
    guard let index = waiting[device]?.firstIndex(where: { $0.id == id }) else { return }
    let waiter = waiting[device]?.remove(at: index)
    waiter?.continuation.resume(throwing: CancellationError())
  }
}
