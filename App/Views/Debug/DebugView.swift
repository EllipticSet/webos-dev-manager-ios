import SwiftUI

struct DebugView: View {
  var device: Device

  @Environment(DeviceStore.self) private var store
  @Environment(AppNavigator.self) private var navigator
  private var service: DeviceService { store.service(for: device) }

  var body: some View {
    ScreenStack(tab: .debug) {
      List {
        Section {
          NavigationLink(value: Route.debug(.crashReports)) {
            Label("Crash Reports", systemImage: "exclamationmark.triangle")
          }
        }
        if device.isDevMode {
          Section {
          } footer: {
            Text("Syslog, dmesg, and ls-monitor require a rooted TV.")
          }
        } else {
          Section("System Logs") {
            NavigationLink(value: Route.debug(.syslog)) {
              Label("Syslog", systemImage: "list.bullet.rectangle")
            }
            NavigationLink(value: Route.debug(.dmesg)) {
              Label("dmesg", systemImage: "cpu")
            }
            NavigationLink(value: Route.debug(.logLevels)) {
              Label("Log Levels", systemImage: "slider.horizontal.3")
            }
          }
          Section("Luna Bus") {
            NavigationLink(value: Route.debug(.lunaMonitor)) {
              Label("ls-monitor", systemImage: "point.3.connected.trianglepath.dotted")
            }
          }
        }
      }
      .readableWidth()
      .navigationTitle("Debug")
      .appMenu()
      .navigationDestination(for: Route.self) { route in
        switch route {
        case .debug(.crashReports): CrashReportsView(service: service)
        case .debug(.crashReport(let report)): CrashReportDetailView(report: report, service: service)
        case .debug(.syslog): LogStreamView(kind: .syslog, service: service)
        case .debug(.dmesg): LogStreamView(kind: .dmesg, service: service)
        case .debug(.logLevels): PmLogLevelsView(service: service)
        case .debug(.lunaMonitor): LunaMonitorView(service: service)
        default: EmptyView()
        }
      }
    }
  }
}

enum DebugDestination: Hashable {
  case crashReports
  case crashReport(CrashReport)
  case syslog
  case dmesg
  case logLevels
  case lunaMonitor
}
