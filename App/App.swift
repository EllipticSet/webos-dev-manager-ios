import SwiftUI

@main
struct DevManagerApp: App {
  @State private var store = DeviceStore()
  @State private var certificates = CertificateStore()
  @State private var settings = AppSettings()
  @State private var lock = AppLock()
  @State private var repositories = RepositoryStore()

  static let windowID = "main"

  init() {
    // Not for each window, which would delete what another one is still using.
    TemporaryFiles.removeAll()
    AppClosing.start()
  }

  var body: some Scene {
    // The value is the TV the window shows, so that opening a TV that already has a window brings
    // that window forward.
    WindowGroup(id: Self.windowID, for: Device.ID.self) { $deviceID in
      AppRootView(deviceID: $deviceID)
        .environment(store)
        .environment(certificates)
        .environment(settings)
        .environment(lock)
        .environment(repositories)
    }
    .commands { AppCommands(store: store, settings: settings, lock: lock) }
  }
}
