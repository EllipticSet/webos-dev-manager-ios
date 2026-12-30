import SwiftUI

extension View {
  /// Adds the top-left menu. On iPhone Duo's outer display in landscape, the vertical bar only has
  /// room for the overflow menu, so the menu's screens go straight into it rather than into a
  /// submenu.
  func appMenu() -> some View {
    modifier(AppMenuModifier())
  }
}

/// The top-left menu shown on every tab in a compact width. In a regular width its screens are in
/// the sidebar instead.
private struct AppMenuModifier: ViewModifier {
  @Environment(AppNavigator.self) private var navigator
  @Environment(DeviceStore.self) private var store
  @Environment(\.supportsMultipleWindows) private var supportsMultipleWindows
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  @Environment(\.verticalSizeClass) private var verticalSizeClass
  @State private var hasHinge = false

  private var isShown: Bool { horizontalSizeClass != .regular }
  private var usesOverflowMenu: Bool { hasHinge && verticalSizeClass == .compact }

  // Only the toolbar's items change with the layout, never the branch, so the content keeps its
  // state when the device rotates, opens or closes.
  func body(content: Content) -> some View {
    if #available(iOS 27.1, *) {
      content
        .toolbar {
          if isShown && !usesOverflowMenu { menu }
        }
        .toolbar {
          if isShown && usesOverflowMenu { ToolbarOverflowMenu { items } }
        }
        .onHingeChange { _, context in hasHinge = context.hinge != nil }
    } else {
      content.toolbar {
        if isShown { menu }
      }
    }
  }

  private var menu: some ToolbarContent {
    ToolbarItem(placement: .topBarLeading) {
      Menu("Menu", systemImage: "line.3.horizontal") { items }
    }
  }

  @ViewBuilder
  private var items: some View {
    if store.devices.count > 1 || supportsMultipleWindows {
      DeviceMenuItems()
      Divider()
    }
    Button("Manage TVs", systemImage: "tv") { navigator.sheet = .manageTVs }
    Button("Certificates", systemImage: "key") { navigator.sheet = .certificates }
    Button("Settings", systemImage: "gearshape") { navigator.sheet = .settings }
    Button("About", systemImage: "doc.text") { navigator.sheet = .about }
  }
}

/// Chooses the window's TV, or shows one in another window.
struct DeviceMenuItems: View {
  @Environment(DeviceStore.self) private var store
  @Environment(AppNavigator.self) private var navigator
  @Environment(\.supportsMultipleWindows) private var supportsMultipleWindows
  @Environment(\.openWindow) private var openWindow

  var body: some View {
    if store.devices.count > 1 {
      DevicePicker(store: store, navigator: navigator)
    }
    if supportsMultipleWindows {
      Button("New Window", systemImage: "macwindow.badge.plus") {
        openWindow(id: DevManagerApp.windowID)
      }
    }
    if navigator.usesSidebar {
      Button("Add TV…", systemImage: "plus") { navigator.isAddingDevice = true }
    }
  }
}
