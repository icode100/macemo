import AppKit
import Carbon.HIToolbox
import ServiceManagement

private final class HotKey {
    private var ref: EventHotKeyRef?
    private var handler: EventHandlerRef?
    var pressed: (() -> Void)?

    func register() -> Bool {
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        guard InstallEventHandler(GetApplicationEventTarget(), { _, _, context in
            guard let context else { return OSStatus(eventNotHandledErr) }
            let key = Unmanaged<HotKey>.fromOpaque(context).takeUnretainedValue()
            key.pressed?()
            return noErr
        }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &handler) == noErr else { return false }
        let id = EventHotKeyID(signature: 0x4D434D4F, id: 1)
        return RegisterEventHotKey(UInt32(kVK_ANSI_E), UInt32(controlKey | cmdKey), id,
                                   GetApplicationEventTarget(), 0, &ref) == noErr
    }

    deinit {
        if let ref { UnregisterEventHotKey(ref) }
        if let handler { RemoveEventHandler(handler) }
    }
}

@main
@MainActor
final class App: NSObject, NSApplicationDelegate {
    private let hotKey = HotKey()
    private let updater = Updater()
    private let defaults = UserDefaults.standard
    private var library: Library!
    private var browser: Browser!
    private var autocomplete: Autocomplete!
    private var statusItem: NSStatusItem!
    private var permissionTimer: Timer?

    static func main() {
        let app = NSApplication.shared
        let delegate = App()
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        finishStartup(retries: CommandLine.arguments.contains("--macemo-restarted") ? 50 : 0)
    }

    private func finishStartup(retries: Int) {
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier!)
        if let existing = others.first(where: { $0.processIdentifier != getpid() }) {
            if retries > 0 {
                DispatchQueue.main.asyncAfter(deadline: .now()+0.2) { [weak self] in self?.finishStartup(retries: retries-1) }
                return
            }
            existing.activate(options: [.activateAllWindows])
            NSApp.terminate(nil)
            return
        }
        do {
            guard let url = Bundle.main.url(forResource: "Emoji", withExtension: "tsv") else {
                throw CocoaError(.fileNoSuchFile)
            }
            library = try Library(catalog: Catalog(url: url))
        } catch {
            alert("Couldn’t load the emoji list", "Rebuild Macemo with its Resources folder. \(error.localizedDescription)")
            NSApp.terminate(nil)
            return
        }
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            button.image = Artwork.menuBarIcon(size: 19)
            button.toolTip = "Macemo"
            button.setAccessibilityLabel("Macemo")
            button.target = self
            button.action = #selector(menuBarClicked)
            button.sendAction(on: [.leftMouseDown, .rightMouseDown])
        }
        autocomplete = Autocomplete(library)
        browser = Browser(library)
        autocomplete.openStickers = { [weak self] anchor in
            guard let self, !self.updater.installing else { return }
            self.browser.show(at: anchor, stickerSearch: true)
        }
        browser.settingsMenu = { [unowned self] in self.menu() }
        browser.changeTyping = { [unowned self] in self.toggleTyping() }
        browser.didOpen = { [unowned self] in self.autocomplete.suspended = true }
        browser.didClose = { [unowned self] in self.autocomplete.suspended = false }
        hotKey.pressed = { [weak self] in self?.toggleBrowser(fromKeyboard: true) }
        browser.hotKeyActive = hotKey.register()
        updater.beforeShow = { [weak self] in self?.browser.hide() }
        updater.importing = { [weak self] in self?.browser.importing ?? false }
        updater.availabilityChanged = { [weak self] tag in
            self?.statusItem.button?.toolTip = tag.map { "Macemo · Update available (" + $0 + ")" } ?? "Macemo"
        }
        updater.start()
        refreshTyping()
        if !defaults.bool(forKey: "welcomed") {
            defaults.set(true, forKey: "welcomed")
            DispatchQueue.main.async { [weak self] in self?.showBrowser() }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if browser != nil { showBrowser() }
        return true
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        updater.installing ? .terminateCancel : .terminateNow
    }

    func applicationWillTerminate(_ notification: Notification) {
        autocomplete?.stop()
        permissionTimer?.invalidate()
    }

    @objc private func menuBarClicked() {
        if NSApp.currentEvent?.type == .rightMouseDown, let button = statusItem.button {
            browser.hide()
            menu().popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.maxY + 4), in: button)
        } else {
            toggleBrowser(fromKeyboard: false)
        }
    }

    private func toggleBrowser(fromKeyboard: Bool) {
        if browser.visible { browser.hide() }
        else { showBrowser(fromKeyboard: fromKeyboard) }
    }

    private func showBrowser(fromKeyboard: Bool = false) {
        guard !updater.installing else { updater.check(manually: true); return }
        refreshTyping()
        let fallback = NSRect(origin: NSEvent.mouseLocation, size: .zero)
        let anchor = statusItem.button.flatMap { button in
            button.window?.convertToScreen(button.convert(button.bounds, to: nil))
        } ?? fallback
        if fromKeyboard, autocomplete.running, let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier,
           pid != getpid() {
            let target = TextTarget(pid: pid)
            if !target.isSecure {
                browser.show(at: target.caret() ?? fallback) { glyph in
                    DispatchQueue.main.async {
                        if !target.insert(glyph) { NSSound.beep() }
                    }
                }
                return
            }
        }
        browser.show(at: fromKeyboard ? fallback : anchor)
    }

    private func refreshTyping() {
        if !AXIsProcessTrusted() {
            autocomplete.stop()
            browser.status = .needsAccess
        } else if !defaults.bool(forKey: "autocomplete") {
            autocomplete.stop()
            browser.status = .paused
        } else {
            browser.status = autocomplete.start() ? .enabled : .unavailable
        }
    }

    private func toggleTyping() {
        if browser.status == .needsAccess {
            browser.hide()
            NSApp.activate(ignoringOtherApps: true)
            let dialog = NSAlert()
            dialog.messageText = "Enable typing shortcuts?"
            dialog.informativeText = """
            Macemo needs Accessibility access to notice a colon and replace a shortcut in the app you’re typing in. It works offline and never saves what you type.

            Turn on Macemo in Privacy & Security → Accessibility. If you use Rocket, pause it first so only one picker handles the colon.
            """
            dialog.addButton(withTitle: "Continue")
            dialog.addButton(withTitle: "Keep using copy")
            guard dialog.runModal() == .alertFirstButtonReturn else { showBrowser(); return }
            defaults.set(true, forKey: "autocomplete")
            let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
            let tried = defaults.bool(forKey: "requestedAccess")
            defaults.set(true, forKey: "requestedAccess")
            if !AXIsProcessTrustedWithOptions([prompt: !tried] as CFDictionary), tried,
               let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                NSWorkspace.shared.open(url)
            }
            permissionTimer?.invalidate()
            let deadline = Date().addingTimeInterval(120)
            permissionTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] timer in
                if AXIsProcessTrusted() || Date() > deadline {
                    timer.invalidate()
                    Task { @MainActor in self?.refreshTyping() }
                }
            }
        } else {
            defaults.set(browser.status != .enabled, forKey: "autocomplete")
            refreshTyping()
        }
    }

    private func menu() -> NSMenu {
        let menu = NSMenu()
        let show = MenuAction("Search emoji") { [weak self] in self?.showBrowser(fromKeyboard: true) }
        if browser.hotKeyActive {
            show.keyEquivalent = "e"
            show.keyEquivalentModifierMask = [.command, .control]
        }
        menu.addItem(show)
        menu.addItem(MenuAction("Search stickers") { [weak self] in
            guard let self, !self.updater.installing else { return }
            self.browser.show(at: NSRect(origin: NSEvent.mouseLocation, size: .zero), stickerSearch: true)
        })
        let toggle = browser.status == .enabled ? "Pause autocomplete" :
                     browser.status == .needsAccess ? "Enable autocomplete…" : "Resume autocomplete"
        menu.addItem(MenuAction(toggle) { [weak self] in self?.toggleTyping() })
        let login = SMAppService.mainApp.status == .enabled
        menu.addItem(MenuAction("Open at login", checked: login) { [weak self] in
            do {
                if login { try SMAppService.mainApp.unregister() }
                else { try SMAppService.mainApp.register() }
                if SMAppService.mainApp.status == .requiresApproval {
                    SMAppService.openSystemSettingsLoginItems()
                }
            } catch {
                self?.browser.hide()
                self?.alert("Couldn’t change login settings", error.localizedDescription)
            }
        })
        if !library.recent.isEmpty {
            menu.addItem(MenuAction("Clear recent emoji") { [weak self] in
                self?.library.clearRecent()
                if self?.browser.visible == true { self?.showBrowser() }
            })
        }
        menu.addItem(.separator())
        menu.addItem(MenuAction(updater.menuTitle) { [weak self] in self?.updater.check(manually: true) })
        menu.addItem(MenuAction("Check automatically each day", checked: updater.automatic) { [weak self] in
            self?.updater.toggleAutomatic()
        })
        menu.addItem(.separator())
        menu.addItem(MenuAction("About Macemo") { [weak self] in
            self?.browser.hide()
            NSApp.activate(ignoringOtherApps: true)
            NSApp.orderFrontStandardAboutPanel(options: [.credits: NSAttributedString(
                string: "Offline emoji, sticker and GIF search.\nUnicode Emoji 17 · CLDR · gemoji · emojilib · emoji-data")])
        })
        menu.addItem(MenuAction("Data licenses") {
            if let url = Bundle.main.url(forResource: "Notices", withExtension: "txt") {
                NSWorkspace.shared.open(url)
            }
        })
        menu.addItem(.separator())
        let quit = MenuAction("Quit Macemo") { NSApp.terminate(nil) }
        quit.keyEquivalent = "q"
        menu.addItem(quit)
        return menu
    }

    private func alert(_ message: String, _ detail: String) {
        let alert = NSAlert()
        alert.messageText = message
        alert.informativeText = detail
        alert.runModal()
    }
}
