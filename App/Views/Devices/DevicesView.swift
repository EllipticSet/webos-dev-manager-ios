import SwiftUI

struct DevicesView: View {
  /// False in the sidebar, where there's nothing to dismiss.
  var isPresentedAsSheet = true
  @Environment(DeviceStore.self) private var store
  @Environment(\.dismiss) private var dismiss
  @Environment(AppNavigator.self) private var navigator
  @Environment(\.supportsMultipleWindows) private var supportsMultipleWindows
  @Environment(\.openWindow) private var openWindow
  @State private var isAdding = false
  @State private var deviceToRemove: Device?

  var body: some View {
    ScreenStack(tab: .manageTVs) {
      List {
        ForEach(store.devices) { device in
          row(for: device)
            .swipeActions(edge: .trailing) {
              // Without the destructive role, which would remove the row before the removal is
              // confirmed, and leave it out if it's canceled.
              Button("Remove", systemImage: "trash") { deviceToRemove = device }
                .tint(.red)
            }
            .contextMenu {
              if supportsMultipleWindows {
                Button("Open in New Window", systemImage: "macwindow.badge.plus") {
                  openWindow(id: DevManagerApp.windowID, value: device.id)
                }
              }
              Button("Edit", systemImage: "pencil") { navigator.devicesPath = [.device(device.id)] }
              Button("Remove", systemImage: "trash", role: .destructive) { deviceToRemove = device }
            }
        }
      }
      .overlay {
        if store.devices.isEmpty {
          ContentUnavailableView {
            Label("No TVs", systemImage: "tv")
          } actions: {
            Button("Add TV", systemImage: "plus") { isAdding = true }
              .prominentButton()
          }
        }
      }
      .readableWidth()
      .navigationTitle("Manage TVs")
      .navigationBarTitleDisplayMode(.inline)
      .navigationDestination(for: Route.self) { route in
        if case .device(let id) = route { editor(for: id) }
      }
      .onChange(of: navigator.devicesPath) { _, path in
        if path.isEmpty { navigator.deviceDraft = nil }
      }
      .toolbar {
        if isPresentedAsSheet {
          ToolbarItem(placement: .confirmationAction) {
            Button("Done", systemImage: "checkmark", role: .confirm) { dismiss() }
          }
        }
        ToolbarItem(placement: .primaryAction) {
          Button("Add TV", systemImage: "plus") { isAdding = true }
        }
      }
      .sheet(isPresented: $isAdding) { AddDeviceFlow().holdsResults() }
      .deviceRemoval($deviceToRemove)
    }
  }

  /// Continues with changes that weren't saved, if the layout changed while editing.
  @ViewBuilder
  private func editor(for id: Device.ID) -> some View {
    if let draft = navigator.deviceDraft, draft.device.id == id {
      DeviceEditorView(
        device: draft.device, secrets: draft.secrets, isNew: false, portText: draft.portText)
    } else if let device = store.devices.first(where: { $0.id == id }) {
      DeviceEditorView(device: device, secrets: store.secrets(for: device), isNew: false)
    }
  }

  /// Tapping a row selects the TV, and the info button edits it, as in Wi-Fi settings.
  private func row(for device: Device) -> some View {
    let isSelected = navigator.device(in: store)?.id == device.id
    return HStack {
      Button {
        navigator.select(device.id, in: store)
      } label: {
        HStack(spacing: 12) {
          Image(systemName: "checkmark")
            .foregroundStyle(.tint)
            .opacity(isSelected ? 1 : 0)
            .accessibilityHidden(true)
          VStack(alignment: .leading) {
            Text(device.name)
              .foregroundStyle(.primary)
            Text("\(device.username)@\(device.host):\(String(device.port))")
              .font(.caption)
              .foregroundStyle(.secondary)
          }
          Spacer(minLength: 0)
        }
        .contentShape(.rect)
      }
      .buttonStyle(.plain)
      .accessibilityAddTraits(isSelected ? .isSelected : [])
      Button("Edit \(device.name)", systemImage: "info.circle") { navigator.devicesPath = [.device(device.id)] }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
    }
  }
}

extension View {
  /// Asks before removing the TV in `device`.
  func deviceRemoval(_ device: Binding<Device?>, onRemove: @escaping () -> Void = {}) -> some View {
    modifier(DeviceRemoval(device: device, onRemove: onRemove))
  }
}

private struct DeviceRemoval: ViewModifier {
  @Binding var device: Device?
  var onRemove: () -> Void
  @Environment(DeviceStore.self) private var store

  func body(content: Content) -> some View {
    // The name goes in the title, which wraps, rather than in the button, which a long name would
    // truncate.
    content.confirmationAlert(
      { "Remove “\($0.name)”?" }, presenting: $device,
      message: { _ in "The credentials saved on this iPhone will be deleted. The TV won't be changed." },
      actionTitle: "Remove", role: .destructive
    ) {
      onRemove()
      store.remove($0)
    }
  }
}
