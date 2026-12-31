import AppKit
import QueueCore
import SwiftUI

@MainActor
public func runApp() {
    let delegate = AppDelegate()
    NSApplication.shared.delegate = delegate
    NSApplication.shared.setActivationPolicy(.accessory)
    // The application does not keep its delegate.
    withExtendedLifetime(delegate) { NSApplication.shared.run() }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate, NSWindowDelegate {
    private let model: AppModel
    private(set) var item: NSStatusItem?
    private var shown: Badge?
    let popover = NSPopover()
    private(set) var windows: [Int: NSWindow] = [:]

    init(model: AppModel = AppModel()) {
        self.model = model
        super.init()
    }

    func applicationDidFinishLaunching(_: Notification) {
        NSApp.mainMenu = mainMenu()
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.target = self
        item.button?.action = #selector(toggle)
        self.item = item
        popover.behavior = .transient
        popover.delegate = self
        update()
        model.start()
    }

    func applicationWillTerminate(_: Notification) { model.stop() }

    /// Draws the item again when what it shows has changed.
    private func update() {
        let badge = withObservationTracking {
            Badge(model.connection, model.snapshot)
        } onChange: { [weak self] in
            Task { @MainActor in self?.update() }
        }
        guard badge != shown else { return }
        shown = badge
        item?.button?.image = badge.image()
        item?.button?.toolTip = badge.text
        item?.button?.setAccessibilityLabel(badge.text)
    }

    @objc private func toggle() {
        guard let button = item?.button else { return }
        if popover.isShown {
            popover.performClose(nil)
            return
        }
        // Made when it opens and thrown away when it closes: a panel nobody sees must cost nothing.
        let panel = PanelView(model: model) { [weak self] in self?.showOutput(of: $0) }
        let controller = NSHostingController(rootView: panel)
        controller.sizingOptions = .preferredContentSize
        popover.contentViewController = controller
        NSApp.activate()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    func popoverDidClose(_: Notification) { popover.contentViewController = nil }

    func showOutput(of job: Job) {
        popover.performClose(nil)
        let window = windows[job.id] ?? {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 820, height: 560),
                                  styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.title = "Job \(job.id)"
            window.contentMinSize = NSSize(width: 420, height: 260)
            window.contentView = NSHostingView(rootView: OutputView(model: model, job: job))
            window.delegate = self
            window.center()
            if let last = windows.values.first(where: \.isVisible) {
                window.setFrameOrigin(NSPoint(x: last.frame.minX + 24, y: last.frame.minY - 24))
            }
            windows[job.id] = window
            return window
        }()
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        windows = windows.filter { $0.value !== window }
        window.contentView = nil  // ends the reading of the file
    }

    /// Never seen, but the shortcuts of the output window come from here.
    private func mainMenu() -> NSMenu {
        let menu = NSMenu()
        func add(_ title: String, _ items: [NSMenuItem]) {
            let submenu = NSMenu(title: title)
            submenu.items = items
            let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            item.submenu = submenu
            menu.addItem(item)
        }
        let find = NSMenuItem(title: "Find", action: #selector(NSTextView.performFindPanelAction(_:)), keyEquivalent: "f")
        find.tag = Int(NSFindPanelAction.showFindPanel.rawValue)
        add("App", [NSMenuItem(title: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")])
        add("Edit", [
            NSMenuItem(title: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c"),
            NSMenuItem(title: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"), find,
        ])
        add("Window", [NSMenuItem(title: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")])
        return menu
    }
}
