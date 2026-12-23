import SwiftUI

@main
struct SoteriaApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        MenuBarExtra {
            MenuPanel().environmentObject(delegate.monitor)
        } label: {
            MenuIcon(monitor: delegate.monitor)
        }
        .menuBarExtraStyle(.window)
    }
}

private struct MenuIcon: View {
    @ObservedObject var monitor: Monitor
    var body: some View { Image(nsImage: monitor.glyph.image).help(monitor.glyph.description) }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let monitor = Monitor()
    func applicationDidFinishLaunching(_: Notification) { monitor.start() }
}
