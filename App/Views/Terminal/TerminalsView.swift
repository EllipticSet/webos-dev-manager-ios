import SwiftTerm
import SwiftUI

struct TerminalsView: View {
  var device: Device
  var terminals: TerminalSessions

  @Environment(DeviceStore.self) private var store
  @State private var isKeyboardShown = false
  @State private var fold: CGRect?

  var body: some View {
    ScreenStack(tab: .terminal) {
      Group {
        if let selected = terminals.selected {
          HStack(spacing: 0) {
            // While iPhone Duo is held like a book, the terminal has one half, so that its lines
            // don't cross the fold, and the other one lists the open terminals.
            if let fold {
              SessionList(terminals: terminals)
                .frame(width: fold.minX)
                .padding(.trailing, fold.width)
            }
            TerminalContent(session: selected)
              .safeAreaInset(edge: .top, spacing: 0) {
                if fold == nil { SessionStrip(terminals: terminals) }
              }
          }
        } else {
          ContentUnavailableView {
            Label("No Open Terminals", systemImage: "apple.terminal")
          } description: {
            Text("Open a shell on \(device.name).")
          } actions: {
            Button("Open Terminal", systemImage: "plus") { openTerminal() }
              .prominentButton()
          }
        }
      }
      .onVerticalFoldChange { fold = $0 }
      .navigationTitle("Terminal")
      // Leaves the height to the terminal.
      .navigationBarTitleDisplayMode(.inline)
      .onScreenCommand(in: .terminal) { command in
        guard command == .newTerminal else { return false }
        openTerminal()
        return true
      }
      .appMenu()
      // The keyboard covers the tab bar, which would otherwise show through it, or on iPhone Duo's
      // vertical bar peek out beside it. Hide Keyboard brings it back.
      .toolbarVisibility(isKeyboardShown ? .hidden : .automatic, for: .tabBar)
      .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
        // iOS also announces a keyboard that never appears, such as when the app returns to the
        // foreground in landscape, and no hiding follows. This tab hears it even while another one
        // is showing, so the tab bar would stay hidden everywhere.
        isKeyboardShown = terminals.selected?.view.isFirstResponder == true
      }
      .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
        isKeyboardShown = false
      }
      .toolbar {
        ToolbarItemGroup(placement: .primaryAction) {
          if let selected = terminals.selected {
            // The keyboard covers the tab bar, so this is also the way out of this tab.
            if isKeyboardShown {
              Button("Hide Keyboard", systemImage: "keyboard.chevron.compact.down") {
                _ = selected.view.resignFirstResponder()
              }
            }
            Button("Close Terminal", systemImage: "xmark") { terminals.close(selected) }
          }
          Button("New Terminal", systemImage: "plus") { openTerminal() }
        }
      }
    }
  }

  private func openTerminal() {
    terminals.open(service: store.service(for: device))
  }
}

/// The open terminals, so it's clear which one is showing and how many are open.
private struct SessionStrip: View {
  var terminals: TerminalSessions
  @Environment(AppSettings.self) private var settings

  var body: some View {
    ScrollViewReader { reader in
      ScrollView(.horizontal) {
        HStack(spacing: 8) {
          ForEach(terminals.sessions) { session in
            chip(for: session)
              .id(session.id)
          }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
      }
      .scrollIndicators(.hidden)
      .background(.bar)
      .onChange(of: terminals.selectedID) {
        withAnimation(.smooth) { reader.scrollTo(terminals.selectedID) }
      }
    }
  }

  private func chip(for session: TerminalSession) -> some View {
    let isSelected = session.id == terminals.selectedID
    return Button {
      terminals.selectedID = session.id
    } label: {
      HStack(spacing: 6) {
        Circle()
          .fill(session.status.color)
          .frame(width: 7, height: 7)
        Text(session.title)
      }
      .font(.subheadline.weight(isSelected ? .semibold : .regular))
      .foregroundStyle(isSelected ? AnyShapeStyle(settings.onAccent) : AnyShapeStyle(.primary))
      .padding(.horizontal, 12)
      .padding(.vertical, 6)
      .background(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.fill.tertiary), in: .capsule)
    }
    .buttonStyle(.plain)
    .accessibilityValue(session.status.title)
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }
}

/// The open terminals, on their own half of iPhone Duo held like a book.
private struct SessionList: View {
  var terminals: TerminalSessions

  var body: some View {
    List {
      ForEach(terminals.sessions) { session in
        let isSelected = session.id == terminals.selectedID
        Button {
          terminals.selectedID = session.id
        } label: {
          HStack(spacing: 10) {
            Circle()
              .fill(session.status.color)
              .frame(width: 8, height: 8)
            Text(session.title)
              .foregroundStyle(.primary)
            Spacer(minLength: 0)
            if isSelected {
              Image(systemName: "checkmark")
                .fontWeight(.semibold)
                .foregroundStyle(.tint)
            }
          }
          .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityValue(session.status.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .swipeActions {
          Button("Close Terminal", systemImage: "xmark", role: .destructive) { terminals.close(session) }
        }
      }
    }
    .contentMargins(.horizontal, 20, for: .scrollContent)
  }
}

extension TerminalSession.Status {
  fileprivate var color: SwiftUI.Color {
    switch self {
    case .connecting: .orange
    case .connected: .green
    case .closed: .gray
    }
  }

  fileprivate var title: String {
    switch self {
    case .connecting: String(localized: "Connecting")
    case .connected: String(localized: "Connected")
    case .closed: String(localized: "Disconnected")
    }
  }
}

private struct TerminalContent: View {
  var session: TerminalSession
  @Environment(AppSettings.self) private var settings
  @Environment(AppNavigator.self) private var navigator
  @Environment(\.horizontalSizeClass) private var sizeClass

  var body: some View {
    // When the layout changes, this can be rebuilt behind a sheet, or in a tab that isn't showing.
    TerminalRepresentable(view: session.view) {
      navigator.tab == .terminal && navigator.sheet == nil && !navigator.isAddingDevice
    }
      .id(session.id)
      // Keeps the text off the display's rounded corners and, in a regular width, the sidebar.
      .padding(.horizontal, 8)
      // Goes on under the bars, while the text stays clear of them. Not under the sidebar, which
      // would darken.
      .background(.black, ignoresSafeAreaEdges: sizeClass == .regular ? .bottom : [.bottom, .horizontal])
      .onChange(of: settings.terminalFontSize, initial: true) { _, size in
        session.view.font = .monospacedSystemFont(ofSize: size, weight: .regular)
      }
      .overlay(alignment: .top) { statusBanner }
  }

  @ViewBuilder
  private var statusBanner: some View {
    switch session.status {
    case .connecting:
      Label("Connecting…", systemImage: "network")
        .banner()
    case .connected:
      EmptyView()
    case .closed(let message):
      HStack {
        Text(message ?? String(localized: "Session ended."))
        Button("Reconnect") { session.start() }
          .buttonStyle(.bordered)
      }
      .banner()
    }
  }
}

extension View {
  fileprivate func banner() -> some View {
    font(.subheadline)
      .padding(12)
      .background(.regularMaterial, in: .rect(cornerRadius: 12))
      .padding()
  }
}

private struct TerminalRepresentable: UIViewRepresentable {
  var view: TerminalView
  var canTakeKeyboard: () -> Bool

  func makeUIView(context: Context) -> TerminalView {
    DispatchQueue.main.async {
      if canTakeKeyboard() { _ = view.becomeFirstResponder() }
    }
    return view
  }

  func updateUIView(_ uiView: TerminalView, context: Context) {}
}
