import SwiftUI

/// One window: hosts the app's content with the splash screen and the lock above it.
struct AppRootView: View {
  /// The TV this window was opened for, or nil for the last one chosen.
  @Binding var deviceID: Device.ID?

  @Environment(DeviceStore.self) private var store
  @Environment(CertificateStore.self) private var certificates
  @Environment(AppSettings.self) private var settings
  @Environment(AppLock.self) private var lock
  @Environment(\.scenePhase) private var scenePhase

  @State private var navigator = AppNavigator()
  @State private var operations = OperationCenter()
  @State private var isShowingSplash = true
  @State private var lockWindow = OverlayWindowPresenter()

  var body: some View {
    ContentView()
      .tint(settings.accent)
      .environment(navigator)
      .environment(operations)
      .focusedSceneValue(navigator)
      .onAppear { navigator.pin(deviceID ?? store.selectedID) }
      .onChange(of: navigator.deviceID) { _, id in deviceID = id }
      .overlay {
        if isShowingSplash {
          SplashView()
            .transition(.opacity)
        }
      }
      .overlayScene(for: lockWindow) {
        guard isShowingSplash else { return }
        // The lock goes up first so the content is never visible between the two.
        updateLockWindow()
        withAnimation(.smooth) { isShowingSplash = false }
        // `scenePhase` here can be the value from before the app became active on a cold launch, so
        // the app's live state is asked instead. If it isn't active yet, the prompt comes from the
        // phase change below.
        if UIApplication.shared.applicationState == .active {
          Task { await lock.promptBiometricsIfNeeded() }
        }
      }
      .onChange(of: lock.isLocked) {
        if !isShowingSplash { updateLockWindow() }
      }
      .onChange(of: lock.hasPasscode) {
        if !isShowingSplash { updateLockWindow() }
      }
      .onChange(of: scenePhase) { _, phase in
        switch phase {
        case .inactive:
          // iOS takes the app switcher's snapshot before the lock from entering the background can
          // appear, so the content has to be covered as soon as the app stops being active.
          if lock.hasPasscode, !lock.isLocked { lockWindow.show(PrivacyCover()) }
        case .active:
          // The app does this too, but possibly after the cover below is gone.
          lock.didBecomeActive()
          if lock.isLocked { updateLockWindow() } else { lockWindow.hide() }
          if !isShowingSplash {
            Task { await lock.promptBiometricsIfNeeded() }
          }
        case .background:
          break
        @unknown default:
          break
        }
      }
  }

  private func updateLockWindow() {
    if lock.isLocked {
      lockWindow.show(
        LockView { eraseEverything() }
          .tint(settings.accent)
          .environment(lock))
    } else if lock.hasPasscode, lockWindow.isSceneInBackground {
      // Unlocked in another window, or the passcode was just set there. This one stays covered in
      // the app switcher until it's opened.
      lockWindow.show(PrivacyCover())
    } else {
      lockWindow.hide()
    }
  }

  private func eraseEverything() {
    store.removeAll()
    certificates.removeAll()
    TemporaryFiles.removeAll()
    IconCache.clear()
    lock.removePasscode()
  }
}

/// Hides the content from the app switcher while the app isn't active.
private struct PrivacyCover: View {
  var body: some View {
    Image(systemName: "lock.fill")
      .font(.largeTitle)
      .foregroundStyle(.secondary)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(Color(.systemBackground))
      .accessibilityHidden(true)
  }
}
