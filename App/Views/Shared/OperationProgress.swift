import SwiftUI

/// Shows the running operation below a screen, which stays usable.
struct OperationProgressInset: ViewModifier {
  @Environment(OperationCenter.self) private var operations
  @Environment(AppNavigator.self) private var navigator
  @Environment(DeviceStore.self) private var store

  func body(content: Content) -> some View {
    content
      .safeAreaInset(edge: .bottom, spacing: 0) {
        if let activity = operations.activity {
          ProgressCard(
            title: activity.title, deviceName: otherDeviceName(for: activity),
            status: activity.status, fraction: activity.fraction,
            waitingCount: operations.pendingCount, onCancel: operations.cancel
          )
          .transition(.move(edge: .bottom).combined(with: .opacity))
        }
      }
      .animation(.smooth, value: operations.activity?.id)
  }

  /// The name of the TV an operation is for, unless it's the one on screen.
  private func otherDeviceName(for activity: OperationCenter.Activity) -> String? {
    guard let device = activity.device, device.id != navigator.device(in: store)?.id else {
      return nil
    }
    return device.name
  }
}

struct ProgressCard: View {
  var title: String
  var deviceName: String?
  var status: String
  var fraction: Double?
  var waitingCount = 0
  var onCancel: (() -> Void)?

  var body: some View {
    HStack(spacing: 14) {
      VStack(alignment: .leading, spacing: 4) {
        Text(title)
          .font(.subheadline.weight(.semibold))
          .lineLimit(2)
        if let fraction {
          ProgressView(value: min(max(fraction, 0), 1))
        }
        if !details.isEmpty {
          Text(details)
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(2)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .accessibilityElement(children: .combine)
      .accessibilityAddTraits(.updatesFrequently)
      if fraction == nil { ProgressView() }
      if let onCancel {
        Button("Cancel", systemImage: "xmark", role: .cancel, action: onCancel)
          .labelStyle(.iconOnly)
          .buttonStyle(.bordered)
          .buttonBorderShape(.circle)
          .tint(.secondary)
          .frame(minWidth: 44, minHeight: 44)
      }
    }
    .padding(.vertical, 10)
    .padding(.horizontal, 18)
    .frame(maxWidth: 520)
    .glassEffect(.regular, in: .rect(cornerRadius: 26))
    .padding(.horizontal)
    .padding(.vertical, 8)
  }

  private var details: String {
    let waiting = waitingCount > 0 ? String(localized: "\(waitingCount) waiting") : ""
    return [deviceName ?? "", status, waiting].filter { !$0.isEmpty }.joined(separator: " · ")
  }
}
