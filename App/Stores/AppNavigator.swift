import Observation
import SwiftUI

enum AppSheet: String, Identifiable {
  case manageTVs, certificates, settings, about

  var id: Self { self }
}

enum MainTab: String {
  case apps, files, terminal, info, debug
  case manageTVs, certificates, settings, about

  static let deviceTabs = [MainTab.apps, .files, .terminal, .info, .debug]

  init(_ sheet: AppSheet) {
    switch sheet {
    case .manageTVs: self = .manageTVs
    case .certificates: self = .certificates
    case .settings: self = .settings
    case .about: self = .about
    }
  }

  /// The sheet that shows this tab's screen in a compact width, for the tabs that are sidebar-only.
  var sheet: AppSheet? {
    switch self {
    case .apps, .files, .terminal, .info, .debug: nil
    case .manageTVs: .manageTVs
    case .certificates: .certificates
    case .settings: .settings
    case .about: .about
    }
  }
}

/// Something chosen in the menu bar that the screen it's about carries out.
enum ScreenCommand {
  case refresh, installIPK, uploadFiles, newFolder, newTerminal
}

/// A screen pushed on another. Every screen's path has this type, as they share a stack when there's
/// a sidebar.
enum Route: Hashable {
  case repositories
  case app(id: String, catalogItem: RepositoryItem?)
  case folder(String)
  case rootSettings
  case debug(DebugDestination)
  case device(Device.ID)
  case certificate(SSHCertificate.ID)
}

/// Changes to a saved TV that haven't been saved yet.
struct DeviceDraft {
  var device: Device
  var secrets: DeviceSecrets
  var portText: String
}

/// What an operation presents when it ends.
struct OperationResult: Identifiable {
  enum Content {
    case preview(URL)
    case export([URL])
    case screenshot(ScreenshotImage)
  }

  let id = UUID()
  var content: Content
}

/// Where one window is: its TV, its screen, and what's open on each of them. It's kept above the
/// layouts, which are rebuilt when the width changes, such as when a window is resized or iPhone Duo
/// opens, so that neither loses the person's place.
@MainActor
@Observable
final class AppNavigator {
  var tab = MainTab.apps {
    // One the previous screen couldn't carry out shouldn't surprise anyone who comes back to it.
    didSet {
      command = nil
      if tab != oldValue { holdPath() }
    }
  }
  var sheet: AppSheet?
  var isAddingDevice = false
  /// Whether the menu's screens are in a sidebar rather than in sheets.
  var usesSidebar = false
  private(set) var deviceID: Device.ID?

  /// Whether an app's details appear beside the list rather than in place of it.
  var showsAppDetailBeside = false
  var appsSection = AppsSection.installed
  var appsPath: [Route] = []
  var filesPath: [Route] = []
  var infoPath: [Route] = []
  var debugPath: [Route] = []
  var devicesPath: [Route] = []
  var certificatesPath: [Route] = []
  var deviceDraft: DeviceDraft?

  var command: ScreenCommand?

  /// How many sheets are open, over which nothing else can be presented.
  fileprivate(set) var openSheetCount = 0
  private var currentResult: OperationResult?
  private var waitingResults: [OperationResult] = []
  private var isChoosingRow = false
  @ObservationIgnored private var terminals: [Device.ID: TerminalSessions] = [:]

  /// The result to present. It's kept here, as the screen the operation started from may be gone.
  var result: OperationResult? { openSheetCount == 0 ? currentResult : nil }
  var hasResult: Bool { currentResult != nil }

  func present(_ content: OperationResult.Content) {
    let result = OperationResult(content: content)
    if currentResult == nil { currentResult = result } else { waitingResults.append(result) }
  }

  /// Removes the files of the result that was dismissed, and goes on to the next one.
  func finishResult() {
    switch currentResult?.content {
    case .preview(let url): TemporaryFiles.remove(url)
    case .export(let urls): urls.forEach(TemporaryFiles.remove)
    case .screenshot, nil: break
    }
    guard !waitingResults.isEmpty else { return currentResult = nil }
    Task {
      // Presenting while the previous one is still closing does nothing.
      try? await Task.sleep(for: .seconds(0.7))
      currentResult = waitingResults.removeFirst()
    }
  }

  /// The window's terminals for a TV. They stay open when another TV is chosen.
  func terminals(for id: Device.ID) -> TerminalSessions {
    if let existing = terminals[id] { return existing }
    let new = TerminalSessions()
    terminals[id] = new
    return new
  }

  func closeTerminals(except ids: [Device.ID]) {
    for id in terminals.keys where !ids.contains(id) {
      terminals.removeValue(forKey: id)?.closeAll()
    }
  }

  func device(in store: DeviceStore) -> Device? {
    store.devices.first { $0.id == deviceID } ?? store.selected
  }

  /// The path of a screen's stack.
  func path(of tab: MainTab) -> Binding<[Route]> {
    let keyPath: ReferenceWritableKeyPath<AppNavigator, [Route]>
    switch tab {
    case .apps: keyPath = \.appsPath
    case .files: keyPath = \.filesPath
    case .info: keyPath = \.infoPath
    case .debug: keyPath = \.debugPath
    case .manageTVs: keyPath = \.devicesPath
    case .certificates: keyPath = \.certificatesPath
    case .terminal, .settings, .about: return .constant([])
    }
    return Binding { self[keyPath: keyPath] } set: { self[keyPath: keyPath] = $0 }
  }

  /// The path of the stack beside the sidebar, which is the same one for every screen. Apps leaves
  /// it empty when there's room for an app's details beside the list.
  var sidebarPath: Binding<[Route]> {
    if isChoosingRow || (tab == .apps && showsAppDetailBeside) { return .constant([]) }
    return path(of: tab)
  }

  /// The row chosen in the sidebar. A row can't be deselected, so the selection is never empty.
  var sidebarRow: Binding<MainTab?> {
    Binding { self.tab } set: { if let tab = $0, tab != self.tab { self.tab = tab } }
  }

  /// SwiftUI empties the stack beside the sidebar when the selected row changes, so the screen's own
  /// path is only given to the stack afterwards, to find the screen as it was left.
  private func holdPath() {
    guard usesSidebar, !path(of: tab).wrappedValue.isEmpty else { return isChoosingRow = false }
    isChoosingRow = true
    Task {
      try? await Task.sleep(for: .milliseconds(50))
      var transaction = Transaction()
      transaction.disablesAnimations = true
      withTransaction(transaction) { isChoosingRow = false }
    }
  }

  /// Keeps the TV the window shows, so that choosing another one in another window doesn't change it.
  func pin(_ id: Device.ID?) {
    guard deviceID != id else { return }
    if deviceID != nil { resetDevicePaths() }
    deviceID = id
  }

  /// Shows a TV in this window. New windows start with the last one chosen anywhere.
  func select(_ id: Device.ID?, in store: DeviceStore) {
    if id != deviceID { resetDevicePaths() }
    deviceID = id
    if let id { store.selectedID = id }
  }

  /// Leaves the screens that only make sense for the previous TV.
  func resetDevicePaths() {
    appsPath = []
    filesPath = []
    infoPath = []
    debugPath = []
  }

  func open(_ sheet: AppSheet) {
    if usesSidebar { tab = MainTab(sheet) } else { self.sheet = sheet }
  }

  /// Starts a closed sheet over the next time, unless it only moved to the sidebar.
  func didClose(_ sheet: AppSheet) {
    guard self.sheet != sheet, tab != MainTab(sheet) else { return }
    switch sheet {
    case .manageTVs:
      devicesPath = []
      deviceDraft = nil
    case .certificates: certificatesPath = []
    case .settings, .about: break
    }
  }

  func edit(_ id: Device.ID) {
    devicesPath = [.device(id)]
    open(.manageTVs)
  }

  func perform(_ command: ScreenCommand) {
    switch command {
    case .refresh: break
    case .installIPK: tab = .apps
    case .uploadFiles, .newFolder: tab = .files
    case .newTerminal: tab = .terminal
    }
    self.command = command
  }
}

extension View {
  /// Carries out a menu bar command while `tab` is showing. `action` returns whether it did.
  func onScreenCommand(in tab: MainTab, _ action: @escaping (ScreenCommand) -> Bool) -> some View {
    modifier(ScreenCommandHandler(tab: tab, action: action))
  }
}

extension View {
  /// Marks a sheet's content, so that what an operation presents waits for the sheet to close.
  func holdsResults() -> some View {
    modifier(ResultHold())
  }
}

private struct ResultHold: ViewModifier {
  @Environment(AppNavigator.self) private var navigator

  func body(content: Content) -> some View {
    content
      .onAppear { navigator.openSheetCount += 1 }
      .onDisappear { navigator.openSheetCount -= 1 }
  }
}

private struct ScreenCommandHandler: ViewModifier {
  var tab: MainTab
  var action: (ScreenCommand) -> Bool
  @Environment(AppNavigator.self) private var navigator

  func body(content: Content) -> some View {
    content.onChange(of: navigator.command, initial: true) { _, command in
      guard let command, navigator.tab == tab else { return }
      // After this update, so that a screen that is only just appearing can present a panel.
      Task {
        guard navigator.command == command, action(command) else { return }
        navigator.command = nil
      }
    }
  }
}

extension EnvironmentValues {
  /// Whether the screen is in the stack that all screens share beside the sidebar.
  @Entry var isInSidebarStack = false
}

/// The stack of a tab's or sheet's screen. Beside the sidebar, there's already one around it.
struct ScreenStack<Content: View>: View {
  var tab: MainTab
  @ViewBuilder var content: Content
  @Environment(AppNavigator.self) private var navigator
  @Environment(\.isInSidebarStack) private var isInSidebarStack

  var body: some View {
    if isInSidebarStack {
      content
    } else {
      NavigationStack(path: navigator.path(of: tab)) { content }
    }
  }
}
