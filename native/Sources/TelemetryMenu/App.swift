import SwiftUI
import AppKit

@main
@MainActor
final class TelemetryApp: NSObject, NSApplicationDelegate {
    private let monitor = Monitor()
    private var item: NSStatusItem!
    private var window: NSWindow!

    static func main() {
        let app = NSApplication.shared
        let delegate = TelemetryApp()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let bar = NSMenu()
        let edit = NSMenu(title: "Edit")
        let top = bar.addItem(withTitle: "Edit", action: nil, keyEquivalent: "")
        top.submenu = edit
        for (title,action,key) in [("Cut","cut:","x"),("Copy","copy:","c"),("Paste","paste:","v"),("Select All","selectAll:","a")] {
            edit.addItem(withTitle: title, action: NSSelectorFromString(action), keyEquivalent: key)
        }
        NSApp.mainMenu = bar
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "waveform.path.ecg", accessibilityDescription: "Mac Telemetry")
        item.button?.toolTip = "Mac Telemetry · 0.5.4"
        item.button?.target = self
        item.button?.action = #selector(toggleWindow)
        let content = NSHostingView(rootView: ScrollView(.vertical) {
            TelemetryRoot(monitor: monitor, publisher: monitor.publisher)
        }.background(Color(red: 0.075, green: 0.088, blue: 0.11)))
        content.sizingOptions = []
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 556, height: min(742, (NSScreen.main?.visibleFrame.height ?? 730) - 48)),
                          styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.contentView = content
        window.title = "Mac Telemetry · 0.5.4"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = NSColor(srgbRed: 0.075, green: 0.088, blue: 0.11, alpha: 1)
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.moveToActiveSpace]
        window.center()
        monitor.applyLaunchSettings()
        show()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        show()
        return true
    }
    private func show() {
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
    @objc private func toggleWindow() {
        if window.isKeyWindow { window.orderOut(nil) } else { show() }
    }
}
