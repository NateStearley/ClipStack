import AppKit
import Carbon.HIToolbox
import ServiceManagement
import os

/// Wires the app together and runs the menu bar item.
public final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let log = Logger(subsystem: "io.github.natestearley.ClipStack", category: "app")
    private let store = HistoryStore()
    private lazy var monitor = ClipboardMonitor(store: store)
    private lazy var picker = PickerController(store: store, monitor: monitor)
    private var statusItem: NSStatusItem?
    private var hotKey: HotKey?
    private let websiteIconsKey = "showWebsiteIcons"
    private var showsWebsiteIcons: Bool { UserDefaults.standard.bool(forKey: websiteIconsKey) }

    public override init() {
        super.init()
    }

    public func applicationDidFinishLaunching(_ notification: Notification) {
        // On unless the user has switched it off.
        UserDefaults.standard.register(defaults: [websiteIconsKey: true])
        if showsWebsiteIcons { store.favicons = FaviconLoader() }
        monitor.start()

        hotKey = HotKey(keyCode: kVK_ANSI_V, modifiers: cmdKey | shiftKey) { [weak self] in
            self?.picker.toggle()
        }
        if hotKey == nil { log.error("Could not register Command-Shift-V") }

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(
            systemSymbolName: "list.clipboard", accessibilityDescription: "Sill"
        )
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item

        if !Paster.isAllowed { Paster.requestPermission() }
        prepareAppsForCursorLookup()
        CaretLocator.startTrackingClicks()
    }

    /// Gets each app ready to report its text cursor before the shortcut is pressed.
    private func prepareAppsForCursorLookup() {
        if let app = NSWorkspace.shared.frontmostApplication { CaretLocator.prepare(app) }
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(applicationActivated),
            name: NSWorkspace.didActivateApplicationNotification, object: nil
        )
    }

    @objc private func applicationActivated(_ notification: Notification) {
        let key = NSWorkspace.applicationUserInfoKey
        if let app = notification.userInfo?[key] as? NSRunningApplication {
            CaretLocator.prepare(app)
        }
    }

    /// Rebuilt each time it opens, so permission warnings stay current.
    public func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        if hotKey == nil {
            let warning = NSMenuItem(title: "⇧⌘V is taken by another app", action: nil, keyEquivalent: "")
            warning.image = symbol("exclamationmark.triangle")
            menu.addItem(warning)
        }
        let show = add(to: menu, "Show Clipboard History", #selector(showHistory), symbol: "list.clipboard")
        if hotKey != nil {
            show.keyEquivalent = "v"
            show.keyEquivalentModifierMask = [.command, .shift]
        }
        menu.addItem(.separator())

        if !Paster.isAllowed {
            add(
                to: menu, "Allow Accessibility Access…",
                #selector(openAccessibilitySettings), symbol: "exclamationmark.triangle"
            )
        }
        if #available(macOS 15.4, *) {
            let behavior = NSPasteboard.general.accessBehavior
            if behavior == .ask || behavior == .alwaysDeny {
                add(
                    to: menu, "Always Allow Pasting from Other Apps…",
                    #selector(openPasteSettings), symbol: "exclamationmark.triangle"
                )
            }
        }

        let clear = add(to: menu, "Clear History", #selector(clearHistory), symbol: "trash")
        if store.items.isEmpty { clear.action = nil }
        let icons = add(
            to: menu, "Show Website Icons", #selector(toggleWebsiteIcons), symbol: "globe"
        )
        icons.state = showsWebsiteIcons ? .on : .off
        icons.toolTip = "Asks each copied link's website for its icon. The link itself is not opened."
        let login = add(to: menu, "Start at Login", #selector(toggleStartAtLogin), symbol: "power")
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(.separator())
        let quit = menu.addItem(
            withTitle: "Quit Sill",
            action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"
        )
        quit.image = symbol("xmark.rectangle")
    }

    @discardableResult
    private func add(
        to menu: NSMenu, _ title: String, _ action: Selector, symbol name: String
    ) -> NSMenuItem {
        let item = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
        item.target = self
        item.image = symbol(name)
        return item
    }

    private func symbol(_ name: String) -> NSImage? {
        NSImage(systemSymbolName: name, accessibilityDescription: nil)
    }

    @objc private func showHistory() {
        picker.show()
    }

    @objc private func clearHistory() {
        store.clear()
    }

    @objc private func toggleWebsiteIcons() {
        let show = !showsWebsiteIcons
        UserDefaults.standard.set(show, forKey: websiteIconsKey)
        store.favicons = show ? FaviconLoader() : nil
    }

    @objc private func openAccessibilitySettings() {
        Paster.requestPermission()
        openSettings(anchor: "Privacy_Accessibility")
    }

    @objc private func openPasteSettings() {
        openSettings(anchor: "Privacy_Pasteboard")
    }

    private func openSettings(anchor: String) {
        let address = "x-apple.systempreferences:com.apple.preference.security?\(anchor)"
        if let url = URL(string: address) { NSWorkspace.shared.open(url) }
    }

    @objc private func toggleStartAtLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled {
                try service.unregister()
            } else {
                try service.register()
                if service.status == .requiresApproval {
                    SMAppService.openSystemSettingsLoginItems()
                }
            }
        } catch {
            log.error("Start at Login failed: \(error.localizedDescription, privacy: .public)")
            NSApp.activate()
            NSAlert(error: error).runModal()
        }
    }
}
