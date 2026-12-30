import SwiftUI

enum LoadState<Value> {
  case loading
  case loaded(Value)
  case failed(String)

  var value: Value? {
    if case .loaded(let value) = self { return value }
    return nil
  }
}

struct ErrorStateView: View {
  var message: String
  var retry: () -> Void

  @Environment(AppNavigator.self) private var navigator
  @Environment(DeviceStore.self) private var store

  var body: some View {
    ContentUnavailableView {
      Label("Couldn't Load", systemImage: "exclamationmark.triangle")
    } description: {
      Text(message)
    } actions: {
      Button("Try Again", systemImage: "arrow.clockwise", action: retry)
      // The way to solve this one is in the TV's settings.
      if message == DeviceError.hostKeyChanged.errorDescription,
        let device = navigator.device(in: store)
      {
        Button("TV Settings", systemImage: "tv") { navigator.edit(device.id) }
      }
    }
  }
}

/// A plain value row, with the value selectable so it can be copied.
struct DetailRow: View {
  var title: LocalizedStringResource
  var value: String

  var body: some View {
    LabeledContent {
      Text(value)
        .textSelection(.enabled)
        .multilineTextAlignment(.trailing)
    } label: {
      Text(title)
    }
  }
}

/// A form's button that deletes something. A label's icon would otherwise keep the accent color.
struct DestructiveRow: View {
  var title: LocalizedStringKey
  var action: () -> Void

  var body: some View {
    Button(role: .destructive, action: action) {
      Label {
        Text(title)
      } icon: {
        Image(systemName: "trash").foregroundStyle(.red)
      }
    }
  }
}
