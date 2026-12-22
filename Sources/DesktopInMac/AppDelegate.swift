import AppKit
import LayoutCore
import ServiceManagement
import WindowSystem

@main
enum Main {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private static let settleDelay: Duration = .seconds(2)
    private static let autoRestoreKey = "autoRestore"
    private static let screenNamesKey = "screenNames"

    private let store = LayoutStore.standard
    private let worker = DispatchQueue(label: "DesktopInMac.windows", qos: .userInitiated)
    private var statusItem: NSStatusItem!
    private var hotKey: HotKey?
    private var layout: Layout?
    private var tracker = ReconnectTracker()
    private var settleTask: Task<Void, Never>?
    private var isLocked = false
    private var lastRestore: String?

    private var autoRestore: Bool {
        get { UserDefaults.standard.bool(forKey: Self.autoRestoreKey) }
        set { UserDefaults.standard.set(newValue, forKey: Self.autoRestoreKey) }
    }

    private var screenNames: ScreenNames {
        get {
            UserDefaults.standard.data(forKey: Self.screenNamesKey)
                .flatMap { try? JSONDecoder().decode(ScreenNames.self, from: $0) } ?? ScreenNames()
        }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: Self.screenNamesKey) }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        UserDefaults.standard.register(defaults: [Self.autoRestoreKey: true])

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "macwindow.on.rectangle",
                                           accessibilityDescription: "Desktop in Mac")
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        statusItem.menu = menu

        do {
            layout = try store.load()
        } catch {
            alert("Your saved layout couldn't be read", "Save it again to replace it.\n\n\(error.localizedDescription)")
        }

        hotKey = HotKey { [weak self] in self?.restoreNow() }
        observeScreens()
        tracker.screensChanged(monitorsConnected: monitorsConnected)
        _ = LayoutEngine.isTrusted(prompt: true)
    }

    // MARK: Watching for the monitor

    private var monitorsConnected: Bool {
        layout?.monitorsConnected(in: Displays.current()) ?? false
    }

    private func observeScreens() {
        NotificationCenter.default.addObserver(
            self, selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(wokeUp), name: NSWorkspace.didWakeNotification, object: nil)
        let session = DistributedNotificationCenter.default()
        session.addObserver(self, selector: #selector(locked), name: .init("com.apple.screenIsLocked"), object: nil)
        session.addObserver(self, selector: #selector(unlocked), name: .init("com.apple.screenIsUnlocked"), object: nil)
    }

    @objc private func screensChanged() {
        tracker.screensChanged(monitorsConnected: monitorsConnected)
        restoreWhenSettled()
    }

    @objc private func wokeUp() {
        tracker.wokeUp()
        restoreWhenSettled()
    }

    @objc private func locked() {
        isLocked = true
    }

    @objc private func unlocked() {
        isLocked = false
        restoreWhenSettled()
    }

    /// Restarts the wait on every change, so a burst of them causes one restore.
    private func restoreWhenSettled() {
        settleTask?.cancel()
        settleTask = Task { [weak self] in
            try? await Task.sleep(for: Self.settleDelay)
            guard !Task.isCancelled, let self, !self.isLocked else { return } // unlocking tries again
            if self.tracker.settled(monitorsConnected: self.monitorsConnected), self.autoRestore {
                self.restore()
            }
        }
    }

    // MARK: Actions

    @objc private func saveLayout() {
        guard ensureTrusted() else { return }
        guard Displays.current().contains(where: { !$0.isBuiltin }) else {
            alert("Connect your monitor first", "The layout is saved for when your monitor is connected.")
            return
        }
        worker.async {
            let captured = LayoutEngine.capture()
            DispatchQueue.main.async { self.finishSaving(captured) }
        }
    }

    private func finishSaving(_ captured: Layout) {
        // The monitor may have been unplugged while the windows were being read.
        guard !captured.windows.isEmpty, captured.displays.contains(where: { !$0.isBuiltin }) else {
            alert("Nothing was saved", "No windows were found on a connected monitor.")
            return
        }
        do {
            try store.save(captured)
            layout = captured
            tracker = ReconnectTracker() // the windows are in place right now
            lastRestore = nil
        } catch {
            alert("The layout couldn't be saved", error.localizedDescription)
        }
    }

    @objc private func restoreNow() {
        guard ensureTrusted() else { return }
        guard layout != nil else {
            alert("No layout saved yet", "Arrange your windows, then choose Save Layout.")
            return
        }
        restore()
    }

    private func restore() {
        guard let layout, LayoutEngine.isTrusted() else { return }
        worker.async {
            let result = LayoutEngine.restore(layout)
            DispatchQueue.main.async {
                let time = Date().formatted(date: .omitted, time: .shortened)
                self.lastRestore = "Restored \(result.placed) of \(result.found) open windows at \(time)"
            }
        }
    }

    private func defaultName(for display: Display) -> String {
        Displays.systemNames()[display.uuid] ?? (display.isBuiltin ? "Laptop screen" : "Monitor")
    }

    private func name(for display: Display) -> String {
        screenNames.name(for: display, connected: Displays.current()) ?? defaultName(for: display)
    }

    @objc private func renameScreen(_ item: NSMenuItem) {
        guard let display = item.representedObject as? Display else { return }
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        field.stringValue = name(for: display)
        field.placeholderString = defaultName(for: display)

        let alert = NSAlert()
        alert.messageText = "Rename “\(name(for: display))”"
        alert.informativeText = "Leave it empty to go back to the original name."
        alert.addButton(withTitle: "Rename")
        alert.addButton(withTitle: "Cancel")
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        screenNames.setName(field.stringValue, for: display, connected: Displays.current())
    }

    @objc private func toggleAutoRestore() {
        autoRestore.toggle()
    }

    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            alert("Start at Login couldn't be changed", error.localizedDescription)
        }
        if SMAppService.mainApp.status == .requiresApproval {
            SMAppService.openSystemSettingsLoginItems()
        }
    }

    @objc private func openAccessibilitySettings() {
        _ = LayoutEngine.isTrusted(prompt: true)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    private func ensureTrusted() -> Bool {
        if LayoutEngine.isTrusted() { return true }
        openAccessibilitySettings()
        return false
    }

    private func alert(_ title: String, _ detail: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = detail
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        if !LayoutEngine.isTrusted() {
            add(to: menu, "Allow Accessibility Access…", #selector(openAccessibilitySettings))
            menu.addItem(.separator())
        }

        if let layout {
            let date = layout.savedAt.formatted(date: .abbreviated, time: .shortened)
            addLabel(to: menu, "Saved \(date) · \(layout.windows.count) windows")
            for display in layout.displays {
                let count = layout.windows.filter { $0.displayUUID == display.uuid }.count
                addLabel(to: menu, "    \(name(for: display)): \(count)")
            }
        } else {
            addLabel(to: menu, "No layout saved yet")
        }
        if let lastRestore { addLabel(to: menu, lastRestore) }
        menu.addItem(.separator())

        add(to: menu, "Save Layout", #selector(saveLayout))
        let restoreItem = add(to: menu, "Restore Now", #selector(restoreNow))
        restoreItem.keyEquivalent = "r"
        restoreItem.keyEquivalentModifierMask = [.control, .option, .command]
        restoreItem.isEnabled = layout != nil
        menu.addItem(.separator())

        let renameItem = NSMenuItem(title: "Rename Screen", action: nil, keyEquivalent: "")
        let screens = NSMenu()
        for display in Displays.current() {
            add(to: screens, "\(name(for: display))…", #selector(renameScreen)).representedObject = display
        }
        renameItem.submenu = screens
        menu.addItem(renameItem)
        add(to: menu, "Restore Automatically", #selector(toggleAutoRestore)).state = autoRestore ? .on : .off
        add(to: menu, "Start at Login", #selector(toggleLogin)).state =
            SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(.separator())

        let quit = add(to: menu, "Quit", #selector(NSApplication.terminate(_:)))
        quit.target = NSApp
        quit.keyEquivalent = "q"
    }

    @discardableResult
    private func add(to menu: NSMenu, _ title: String, _ action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        menu.addItem(item)
        return item
    }

    private func addLabel(to menu: NSMenu, _ title: String) {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        menu.addItem(item)
    }
}
