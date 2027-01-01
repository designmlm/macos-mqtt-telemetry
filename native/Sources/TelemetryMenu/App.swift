import SwiftUI
import AppKit
import Combine

@main
@MainActor
final class TelemetryApp: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    private let monitor = Monitor()
    private var item: NSStatusItem!
    private var window: NSWindow!
    private var showingWarning = false
    private var subscriptions = Set<AnyCancellable>()

    static func main() {
        let app = NSApplication.shared
        let delegate = TelemetryApp()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let bar = NSMenu()
        let appMenu = NSMenu(title: "Mac Telemetry")
        bar.addItem(withTitle: appMenu.title, action: nil, keyEquivalent: "").submenu = appMenu
        appMenu.addItem(withTitle: "About Mac Telemetry", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "").target = NSApp
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Hide Mac Telemetry", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h").target = NSApp
        appMenu.addItem(withTitle: "Quit Mac Telemetry", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q").target = NSApp
        let file = NSMenu(title: "File")
        bar.addItem(withTitle: file.title, action: nil, keyEquivalent: "").submenu = file
        file.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        let edit = NSMenu(title: "Edit")
        let top = bar.addItem(withTitle: "Edit", action: nil, keyEquivalent: "")
        top.submenu = edit
        for (title,action,key) in [("Cut","cut:","x"),("Copy","copy:","c"),("Paste","paste:","v"),("Select All","selectAll:","a")] {
            edit.addItem(withTitle: title, action: NSSelectorFromString(action), keyEquivalent: key)
        }
        NSApp.mainMenu = bar
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "waveform.path.ecg", accessibilityDescription: "Mac Telemetry")
        let menu = NSMenu(title: "Mac Telemetry")
        menu.delegate = self
        menu.autoenablesItems = false
        menu.addItem(NSMenuItem())
        menu.addItem(.separator())
        let open = menu.addItem(withTitle: "Open Mac Telemetry", action: #selector(show), keyEquivalent: "")
        open.target = self
        open.image = NSImage(systemSymbolName: "macwindow", accessibilityDescription: nil)
        let refresh = menu.addItem(withTitle: "Refresh Now", action: #selector(refreshNow), keyEquivalent: "")
        refresh.target = self
        refresh.image = NSImage(systemSymbolName: "arrow.clockwise", accessibilityDescription: nil)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Mac Telemetry", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "").target = NSApp
        item.menu = menu
        let content = NSHostingView(rootView: ScrollView(.vertical) {
            TelemetryRoot(monitor: monitor, publisher: monitor.publisher)
        }.background(Color(red: 0.075, green: 0.088, blue: 0.11)))
        content.sizingOptions = []
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 556, height: min(742, (NSScreen.main?.visibleFrame.height ?? 730) - 48)),
                          styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.delegate = self
        window.contentView = content
        window.title = "Mac Telemetry · 0.5.8"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = NSColor(srgbRed: 0.075, green: 0.088, blue: 0.11, alpha: 1)
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.moveToActiveSpace]
        window.center()
        monitor.objectWillChange.merge(with: monitor.publisher.objectWillChange)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.updateStatus() }
            .store(in: &subscriptions)
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.monitor.didWake() }
            .store(in: &subscriptions)
        monitor.applyLaunchSettings()
        updateStatus()
        if !monitor.startHidden || monitor.publisher.issue != nil { show() }
    }

    private func updateStatus() {
        guard let button = item.button else { return }
        let value = monitor.menuValue
        let title = value.isEmpty ? "" : " " + value
        if button.title != title {
            item.length = value.isEmpty ? NSStatusItem.squareLength : NSStatusItem.variableLength
            button.imagePosition = value.isEmpty ? .imageOnly : .imageLeading
            button.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
            button.title = title
        }
        let publisher = monitor.publisher
        let symbol = publisher.issue == nil ? "waveform.path.ecg" : "exclamationmark.triangle"
        if showingWarning != (publisher.issue != nil) {
            showingWarning = publisher.issue != nil
            button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: "Mac Telemetry")
        }
        var lines = [window.title, monitor.status + " · " + publisher.status]
        if !value.isEmpty { lines.append(monitor.menuMetric.title + " " + value) }
        if let issue = publisher.issue { lines.append(issue) }
        button.toolTip = lines.joined(separator: "\n")
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        show()
        return true
    }
    func menuWillOpen(_ menu: NSMenu) {
        let host = NSHostingView(rootView: ReadingsMenu(monitor: monitor, publisher: monitor.publisher))
        host.setFrameSize(host.fittingSize)
        menu.items.first?.view = host
        menu.items.first { $0.action == #selector(refreshNow) }?.isEnabled = !monitor.busy && !monitor.enabled.isEmpty
    }

    func menuDidClose(_ menu: NSMenu) {
        menu.items.first?.view = nil
    }

    @objc private func refreshNow() { monitor.refresh() }

    @objc private func show() {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        // Wait until AppKit has finished dismissing the window.
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.window.isVisible else { return }
            NSApp.setActivationPolicy(.accessory)
        }
    }
}
