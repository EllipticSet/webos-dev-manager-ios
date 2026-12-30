import QuickLook
import SwiftUI

struct ContentView: View {
  @Environment(DeviceStore.self) private var store
  @Environment(OperationCenter.self) private var operations
  @Environment(AppNavigator.self) private var navigator
  @State private var previewURL: URL?
  @State private var exportURLs: [URL] = []
  @State private var isExporting = false
  @State private var screenshot: ScreenshotImage?

  private var device: Device? { navigator.device(in: store) }

  var body: some View {
    @Bindable var navigator = navigator
    MainTabsView(device: device)
    .onChange(of: device?.id) { _, id in navigator.pin(id) }
    .onChange(of: device, initial: true) { _, device in operations.device = device }
    .onChange(of: store.devices.map(\.id)) { _, ids in navigator.closeTerminals(except: ids) }
    .sheet(isPresented: $navigator.isAddingDevice) {
      AddDeviceFlow().holdsResults()
    }
    .sheet(item: $navigator.sheet) { sheet in
      Group {
        switch sheet {
        case .manageTVs: DevicesView()
        case .certificates: CertificatesView()
        case .settings: SettingsView()
        case .about: AboutSheet()
        }
      }
      .holdsResults()
      .onDisappear { navigator.didClose(sheet) }
    }
    .modifier(
      ResultPresenter(
        previewURL: $previewURL, exportURLs: $exportURLs, isExporting: $isExporting,
        screenshot: $screenshot)
    )
    .alert(
      operations.failure?.title ?? "", isPresented: isShowingFailure,
      presenting: operations.failure
    ) { failure in
      if let device, failure.message == DeviceError.hostKeyChanged.errorDescription {
        Button("TV Settings") { navigator.edit(device.id) }
      }
      Button("OK", role: .cancel) {}
    } message: { failure in
      Text(failure.message)
    }
    .readsFold()
  }

  /// A failure waits for an open sheet or file, over which an alert can't appear.
  private var isShowingFailure: Binding<Bool> {
    Binding {
      operations.failure != nil && navigator.openSheetCount == 0 && !navigator.hasResult
    } set: {
      if !$0 { operations.failure = nil }
    }
  }
}

/// Presents what operations end with: a file to look at or save, or a screenshot.
private struct ResultPresenter: ViewModifier {
  @Binding var previewURL: URL?
  @Binding var exportURLs: [URL]
  @Binding var isExporting: Bool
  @Binding var screenshot: ScreenshotImage?
  @Environment(AppNavigator.self) private var navigator

  func body(content: Content) -> some View {
    content
      .onChange(of: navigator.result?.id) {
        switch navigator.result?.content {
        case .preview(let url): previewURL = url
        case .export(let urls):
          exportURLs = urls
          isExporting = true
        case .screenshot(let image): screenshot = image
        case nil: break
        }
      }
      .quickLookPreview($previewURL)
      .onChange(of: previewURL) { previous, current in
        if previous != nil, current == nil { navigator.finishResult() }
      }
      .background {
        Color.clear.fileMover(isPresented: $isExporting, files: exportURLs) { _ in
          navigator.finishResult()
        } onCancellation: {
          navigator.finishResult()
        }
      }
      .background {
        Color.clear.sheet(item: $screenshot) {
          navigator.finishResult()
        } content: {
          ScreenshotView(screenshot: $0)
        }
      }
  }
}

/// In a regular width, such as on the inner display of iPhone Duo, the tabs move into a sidebar
/// that also holds the screens the top-left menu opens in a compact width.
private struct MainTabsView: View {
  /// Nil until a TV is added.
  var device: Device?
  @Environment(AppNavigator.self) private var navigator
  @Environment(\.horizontalSizeClass) private var sizeClass
  /// This window's screen, for when iOS closes the app in the background.
  @SceneStorage("selectedTab") private var savedTab: MainTab?
  @State private var lastDeviceTab = MainTab.apps
  /// Whether the sidebar is open where it fits beside the screen, as the person last left it.
  @AppStorage("showsSidebar") private var showsSidebar = true
  @State private var isSidebarOpen = true
  /// Whether the sidebar fits beside the screen: on every iPad, also in portrait, but not in a
  /// narrow window or on iPhone Duo in portrait.
  @State private var fitsSidebar = true
  @State private var narrowVisibility = NavigationSplitViewVisibility.automatic

  /// By itself, iPadOS keeps the sidebar closed in portrait.
  private var sidebarVisibility: Binding<NavigationSplitViewVisibility> {
    Binding {
      guard fitsSidebar else { return narrowVisibility }
      return isSidebarOpen ? .all : .detailOnly
    } set: {
      if fitsSidebar { isSidebarOpen = $0 != .detailOnly } else { narrowVisibility = $0 }
    }
  }

  var body: some View {
    @Bindable var navigator = navigator
    Group {
      if sizeClass == .regular {
        NavigationSplitView(columnVisibility: sidebarVisibility) {
          MainSidebar(device: device)
        } detail: {
          // One stack for every screen, whose path is that of the one chosen. A stack for each
          // would lose its place, or stay on screen, when another row is chosen.
          NavigationStack(path: navigator.sidebarPath) {
            screen(for: navigator.tab)
          }
          .environment(\.isInSidebarStack, true)
          .modifier(OperationProgressInset())
        }
        .navigationSplitViewStyle(.balanced)
        .onGeometryChange(for: Bool.self) { $0.size.width >= 740 } action: {
          fitsSidebar = $0
          if $0 { isSidebarOpen = showsSidebar }
        }
        .task(id: isSidebarOpen) {
          // The system also closes the sidebar, just before the window becomes too narrow for it.
          // Only what stays closed or open at the same width was the person's choice.
          try? await Task.sleep(for: .seconds(0.5))
          if !Task.isCancelled, fitsSidebar { showsSidebar = isSidebarOpen }
        }
      } else if device == nil {
        NavigationStack {
          WelcomeView().appMenu()
        }
      } else {
        TabView(selection: $navigator.tab) {
          Tab("Apps", systemImage: "square.grid.2x2.fill", value: MainTab.apps) {
            screen(for: .apps).modifier(OperationProgressInset())
          }
          Tab("Files", systemImage: "folder.fill", value: MainTab.files) {
            screen(for: .files).modifier(OperationProgressInset())
          }
          Tab("Terminal", systemImage: "apple.terminal.fill", value: MainTab.terminal) {
            screen(for: .terminal).modifier(OperationProgressInset())
          }
          Tab("Info", systemImage: "info.circle.fill", value: MainTab.info) {
            screen(for: .info).modifier(OperationProgressInset())
          }
          Tab("Debug", systemImage: "ladybug.fill", value: MainTab.debug) {
            screen(for: .debug).modifier(OperationProgressInset())
          }
        }
      }
    }
    .onAppear {
      // Without a sidebar, a menu screen would open the app with a sheet over it.
      if !AppClosing.wasClosed, let savedTab, sizeClass == .regular || savedTab.sheet == nil {
        navigator.tab = savedTab
      }
      carryScreenAcrossLayouts()
    }
    .onChange(of: navigator.tab) { _, tab in
      savedTab = tab
      if tab.sheet == nil { lastDeviceTab = tab }
    }
    .onChange(of: sizeClass) { carryScreenAcrossLayouts() }
  }

  /// The TV's screens are rebuilt for a new TV, but the sidebar isn't, so choosing a TV keeps it in
  /// place.
  @ViewBuilder
  private func screen(for tab: MainTab) -> some View {
    switch tab {
    case .apps, .files, .terminal, .info, .debug:
      if let device {
        deviceScreen(for: tab, device: device).id(device.id)
      } else {
        WelcomeView()
      }
    case .manageTVs: DevicesView(isPresentedAsSheet: false)
    case .certificates: CertificatesView(isPresentedAsSheet: false)
    case .settings: SettingsView(isPresentedAsSheet: false)
    case .about: AboutView()
    }
  }

  @ViewBuilder
  private func deviceScreen(for tab: MainTab, device: Device) -> some View {
    switch tab {
    case .files: FilesRootView(device: device)
    case .terminal: TerminalsView(device: device, terminals: navigator.terminals(for: device.id))
    case .info: InfoView(device: device)
    case .debug: DebugView(device: device)
    default: AppsView(device: device)
    }
  }

  /// Keeps a menu screen open when the width changes, such as when iPhone Duo opens or closes: as a
  /// sheet in a compact width, where the sidebar's screens aren't available, and in the sidebar
  /// otherwise.
  private func carryScreenAcrossLayouts() {
    navigator.usesSidebar = sizeClass == .regular
    if sizeClass == .compact {
      guard let sheet = navigator.tab.sheet else { return }
      navigator.tab = lastDeviceTab
      navigator.sheet = sheet
    } else if let sheet = navigator.sheet {
      navigator.sheet = nil
      navigator.tab = MainTab(sheet)
    }
  }
}

private struct MainSidebar: View {
  var device: Device?
  @Environment(AppNavigator.self) private var navigator

  var body: some View {
    List(selection: navigator.sidebarRow) {
      if let device {
        Section {
          Menu {
            DeviceMenuItems()
          } label: {
            HStack {
              Label(device.name, systemImage: "tv")
                .fontWeight(.semibold)
              Spacer(minLength: 0)
              Image(systemName: "chevron.up.chevron.down")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            }
            .contentShape(.rect)
          }
          .buttonStyle(.plain)
          .accessibilityLabel("Choose TV")
          .accessibilityValue(device.name)
        }
      }
      Section {
        Label("Apps", systemImage: "square.grid.2x2").tag(MainTab.apps)
        Label("Files", systemImage: "folder").tag(MainTab.files)
        Label("Terminal", systemImage: "apple.terminal").tag(MainTab.terminal)
        Label("Info", systemImage: "info.circle").tag(MainTab.info)
        Label("Debug", systemImage: "ladybug").tag(MainTab.debug)
      }
      Section {
        Label("Manage TVs", systemImage: "tv").tag(MainTab.manageTVs)
        Label("Certificates", systemImage: "key").tag(MainTab.certificates)
        Label("Settings", systemImage: "gearshape").tag(MainTab.settings)
        Label("About", systemImage: "doc.text").tag(MainTab.about)
      }
    }
    .navigationTitle("Dev Manager")
  }
}

private struct WelcomeView: View {
  @Environment(AppNavigator.self) private var navigator

  var body: some View {
    ContentUnavailableView {
      Label("No TVs", systemImage: "tv")
    } description: {
      Text("Add a webOS TV with Developer Mode or root to install apps, manage files, and open a terminal.")
    } actions: {
      Button("Add TV", systemImage: "plus") { navigator.isAddingDevice = true }
        .prominentButton()
    }
  }
}

private struct AboutSheet: View {
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    NavigationStack {
      AboutView()
        .toolbar {
          ToolbarItem(placement: .confirmationAction) {
            Button("Done", systemImage: "checkmark", role: .confirm) { dismiss() }
          }
        }
    }
  }
}
