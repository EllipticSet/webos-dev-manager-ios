import SwiftUI

/// The menu bar on iPad, and the shortcuts of a hardware keyboard. Everything here is also in the
/// app's screens. Items that don't apply are disabled rather than hidden.
struct AppCommands: Commands {
  var store: DeviceStore
  var settings: AppSettings
  var lock: AppLock

  @FocusedValue(AppNavigator.self) private var navigator

  private var isBlocked: Bool {
    guard let navigator else { return true }
    return lock.isLocked || navigator.sheet != nil || navigator.isAddingDevice || navigator.openSheetCount > 0
      || navigator.hasResult
  }
  private var hasNoDevice: Bool { isBlocked || navigator?.device(in: store) == nil }

  var body: some Commands {
    CommandGroup(replacing: .appInfo) {
      Button("About Dev Manager", systemImage: "doc.text") { navigator?.open(.about) }
        .disabled(isBlocked)
    }
    // Settings itself opens the app's page in the system's Settings.
    CommandGroup(after: .appSettings) {
      Button("App Preferences…", systemImage: "gearshape") { navigator?.open(.settings) }
        .disabled(isBlocked)
    }
    CommandGroup(after: .newItem) {
      // Follows the system's New Window.
      Button("New Terminal", systemImage: "apple.terminal") { navigator?.perform(.newTerminal) }
        .keyboardShortcut("t")
        .disabled(hasNoDevice)
      Button("New Folder…", systemImage: "folder.badge.plus") { navigator?.perform(.newFolder) }
        .keyboardShortcut("n", modifiers: [.shift, .command])
        .disabled(hasNoDevice)
      Divider()
      Button("Install IPK…", systemImage: "square.and.arrow.down") { navigator?.perform(.installIPK) }
        .keyboardShortcut("o")
        .disabled(hasNoDevice)
      Button("Upload Files…", systemImage: "arrow.up.doc") { navigator?.perform(.uploadFiles) }
        .keyboardShortcut("u", modifiers: [.shift, .command])
        .disabled(hasNoDevice)
    }
    CommandGroup(before: .sidebar) {
      tabButton("Apps", systemImage: "square.grid.2x2", tab: .apps, key: "1")
      tabButton("Files", systemImage: "folder", tab: .files, key: "2")
      tabButton("Terminal", systemImage: "apple.terminal", tab: .terminal, key: "3")
      tabButton("Info", systemImage: "info.circle", tab: .info, key: "4")
      tabButton("Debug", systemImage: "ladybug", tab: .debug, key: "5")
      Divider()
      Button("Refresh", systemImage: "arrow.clockwise") { navigator?.perform(.refresh) }
        .keyboardShortcut("r")
        .disabled(hasNoDevice || ![.apps, .files, .info].contains(navigator?.tab))
      Divider()
      Button("Larger Terminal Text", systemImage: "textformat.size.larger") {
        settings.terminalFontSize += 1
      }
      .keyboardShortcut("+")
      .disabled(settings.terminalFontSize >= AppSettings.terminalFontSizes.upperBound)
      Button("Smaller Terminal Text", systemImage: "textformat.size.smaller") {
        settings.terminalFontSize -= 1
      }
      .keyboardShortcut("-")
      .disabled(settings.terminalFontSize <= AppSettings.terminalFontSizes.lowerBound)
      Divider()
    }
    SidebarCommands()
    CommandMenu("TV") {
      if let navigator, store.devices.count > 1 {
        DevicePicker(store: store, navigator: navigator)
          .disabled(isBlocked)
        Divider()
      }
      Button("Add TV…", systemImage: "plus") { navigator?.isAddingDevice = true }
        .disabled(isBlocked)
      Button("Manage TVs", systemImage: "tv") { navigator?.open(.manageTVs) }
        .disabled(isBlocked)
      Button("Certificates", systemImage: "key") { navigator?.open(.certificates) }
        .disabled(isBlocked)
    }
  }

  private func tabButton(
    _ title: LocalizedStringKey, systemImage: String, tab: MainTab, key: KeyEquivalent
  ) -> some View {
    Button(title, systemImage: systemImage) { navigator?.tab = tab }
      .keyboardShortcut(key)
      .disabled(hasNoDevice)
  }
}

/// Chooses the window's TV, inside a menu.
struct DevicePicker: View {
  var store: DeviceStore
  var navigator: AppNavigator

  var body: some View {
    Picker(
      "Choose TV",
      selection: Binding {
        navigator.device(in: store)?.id
      } set: {
        navigator.select($0, in: store)
      }
    ) {
      ForEach(store.devices) { Text($0.name).tag(Optional($0.id)) }
    }
    .pickerStyle(.inline)
  }
}
