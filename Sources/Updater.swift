import AppKit

private final class UpdateSurface: FlippedView {
    override func draw(_ dirtyRect: NSRect) {
        NSColor.windowBackgroundColor.setFill()
        bounds.fill()
    }
}

/// GitHub release text is untrusted display text. It never becomes HTML,
/// clickable content, a command, or the source of a download URL.
@MainActor
final class UpdatePanel: NSObject, NSWindowDelegate {
    let window = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 480, height: 452),
                         styleMask: [.titled, .closable], backing: .buffered, defer: false)
    private let heading = label("", 19, .bold)
    private let version = label("", 13, color: .secondaryLabelColor)
    private let info = NSTextField(wrappingLabelWithString: "")
    private let notes = NSTextView()
    private let install = NSButton()
    private let cancel = NSButton()
    private let activity = NSProgressIndicator()
    private var action: (() -> Void)?
    var closed: (() -> Void)?

    override init() {
        super.init()
        window.title = "Macemo Updates"
        window.isReleasedWhenClosed = false
        window.hidesOnDeactivate = false
        window.delegate = self
        let view = UpdateSurface(frame: window.contentView!.bounds)
        window.contentView = view
        view.place(PickerLogo(), 22, 20, 42, 42)
        view.place(heading, 78, 16, 375, 26)
        view.place(version, 78, 45, 375, 19)
        view.place(label("Release notes from icode100/macemo", 12, .semibold, color: .secondaryLabelColor), 22, 83, 435, 19)
        let scroll = NSScrollView()
        scroll.borderType = .bezelBorder
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        view.place(scroll, 22, 106, 436, 215)
        notes.frame = NSRect(origin: .zero, size: scroll.contentSize)
        notes.isEditable = false
        notes.isRichText = false
        notes.isAutomaticLinkDetectionEnabled = false
        notes.isVerticallyResizable = true
        notes.isHorizontallyResizable = false
        notes.autoresizingMask = [.width]
        notes.textContainer?.widthTracksTextView = true
        notes.textContainerInset = NSSize(width: 10, height: 10)
        notes.font = .systemFont(ofSize: 13)
        notes.setAccessibilityLabel("Release notes")
        scroll.documentView = notes
        info.font = .systemFont(ofSize: 12)
        info.textColor = .secondaryLabelColor
        view.place(info, 23, 335, 434, 55)
        for button in [install, cancel] {
            button.bezelStyle = .rounded
            button.target = self
        }
        install.title = "Update & Restart"
        install.action = #selector(confirmed)
        install.bezelColor = .macemoYellow
        // Return must not accept an update while the release notes are being read.
        cancel.keyEquivalent = "\u{1b}"
        cancel.action = #selector(dismiss)
        view.place(cancel, 188, 397, 108, 34)
        view.place(install, 306, 397, 155, 34)
        activity.style = .spinning
        activity.controlSize = .small
        activity.isDisplayedWhenStopped = false
        view.place(activity, 24, 405, 18, 18)
    }

    @objc private func confirmed() {
        let choice = action
        action = nil
        choice?()
    }
    @objc private func dismiss() { window.close() }
    func windowWillClose(_ notification: Notification) { action = nil; closed?() }

    func show() {
        if !window.isVisible { window.center() }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func display(title: String, versions: String, text: String, detail: String,
                 working: Bool = false, installing: Bool = false, approve: (() -> Void)? = nil) {
        heading.stringValue = title
        version.stringValue = versions
        notes.string = text
        notes.scrollRangeToVisible(NSRange(location: 0, length: 0))
        info.stringValue = detail
        action = approve
        install.isHidden = approve == nil
        install.isEnabled = approve != nil
        cancel.frame.origin.x = approve == nil ? 353 : 188
        cancel.title = approve == nil ? "Close" : "Later"
        cancel.isHidden = installing
        window.standardWindowButton(.closeButton)?.isEnabled = !installing
        if working { activity.startAnimation(nil) } else { activity.stopAnimation(nil) }
    }
}

@MainActor
final class Updater {
    private let defaults = UserDefaults.standard
    private lazy var panel = UpdatePanel()
    private var timer: Timer?
    private var checking = false
    private var manual = false
    private var available: String?
    private(set) var installing = false
    private let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
    private let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""
    var beforeShow: (() -> Void)?
    var importing: (() -> Bool)?
    var availabilityChanged: ((String?) -> Void)?
    var automatic: Bool { defaults.bool(forKey: "checkForUpdates") }
    var menuTitle: String {
        if installing { return "Updating Macemo…" }
        if checking { return "Checking for Updates…" }
        return available.map { "Check for Updates…  ·  \($0) available" } ?? "Check for Updates…"
    }

    func start() {
        timer?.invalidate()
        guard automatic else { return }
        checkIfDue()
        timer = .scheduledTimer(withTimeInterval: 3600, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.checkIfDue() }
        }
    }

    func toggleAutomatic() {
        defaults.set(!automatic, forKey: "checkForUpdates")
        start()
    }

    private func checkIfDue() {
        guard automatic, !checking, !installing, !manual else { return }
        if let previous = defaults.object(forKey: "lastUpdateCheck") as? Date,
           Date().timeIntervalSince(previous) < 86400 { return }
        check(manually: false)
    }

    func check(manually: Bool) {
        if manually {
            beforeShow?()
            if installing { panel.show(); return }
            manual = true
            panel.closed = { [weak self] in self?.manual = false }
            panel.display(title: "Checking for updates…", versions: "Installed  \(version)", text: "",
                          detail: "Checking GitHub for the latest Macemo release.", working: true)
            panel.show()
        }
        guard !checking else { return }
        checking = true
        defaults.set(Date(), forKey: "lastUpdateCheck")
        Task {
            defer { checking = false }
            do {
                let release = try await Release.latest()
                guard let current = AppVersion(version) else { throw UpdateError.release }
                let newer = try current < release.version()
                available = newer ? release.tag_name : nil
                availabilityChanged?(available)
                // Background checks stop here. Only the visible review panel
                // can authorize installation of this particular release.
                guard manual else { return }
                review(release, newer: newer, current: current)
            } catch {
                if manual { failure(error) }
            }
        }
    }

    private func review(_ release: Release, newer: Bool, current: AppVersion) {
        let versions = "Installed  \(version)    ·    Latest  \(release.tag_name)"
        let notes = release.notes
        guard newer else {
            panel.display(title: "You’re up to date", versions: versions,
                          text: notes.isEmpty ? "No release notes were provided." : notes,
                          detail: "No newer stable version is available.")
            return
        }
        guard !notes.isEmpty, let asset = try? release.asset(signature: false),
              (try? release.asset(signature: true)) != nil else {
            panel.display(title: "Update unavailable", versions: versions, text: notes,
                          detail: "This release needs notes, an installer and its signature before it can be installed.")
            return
        }
        let size = ByteCountFormatter.string(fromByteCount: Int64(asset.size), countStyle: .file)
        panel.display(title: "Macemo \(release.tag_name) is available", versions: versions, text: notes,
            detail: "Update & Restart downloads \(size), verifies the release signature and replaces Macemo. Your sticker library and settings stay in place. macOS may ask you to allow Accessibility again.") { [weak self] in
            self?.install(release, current: current)
        }
    }

    private func install(_ release: Release, current: AppVersion) {
        guard manual, !installing, let number = Int(build),
              let key = Bundle.main.url(forResource: "Macemo-release", withExtension: "pub")
        else { failure(UpdateError.verify); return }
        guard importing?() != true else {
            panel.display(title: "Import in progress", versions: "Installed  \(version)", text: release.notes,
                          detail: "Wait for the sticker import to finish, then check again.")
            return
        }
        beforeShow?()
        installing = true
        let app = Bundle.main.bundleURL
        panel.display(title: "Updating Macemo…", versions: "\(version) → \(release.tag_name)", text: release.notes,
                      detail: "Downloading and verifying this release before restarting.", working: true, installing: true)
        Task {
            do {
                let swap = try await UpdateSwap.prepare(release, app: app, key: key, current: current, build: number)
                do {
                    try UpdateSwap.installation(app)
                    let metadata = try ReleaseVerifier.metadata(app)
                    guard metadata["CFBundleVersion"] == build, metadata["CFBundleShortVersionString"] == version
                    else { throw UpdateError.install }
                    try swap.swap()
                } catch { swap.discardStage(); throw error }
                let config = NSWorkspace.OpenConfiguration()
                config.createsNewApplicationInstance = true
                config.arguments = ["--macemo-restarted"]
                do {
                    let opened = try await NSWorkspace.shared.openApplication(at: app, configuration: config)
                    guard opened.processIdentifier != getpid() else { throw UpdateError.install }
                } catch {
                    do { try swap.swap(); swap.discardStage() }
                    catch { throw UpdateError.install }
                    throw UpdateError.install
                }
                swap.discardStage()
                installing = false
                NSApp.terminate(nil)
            } catch {
                installing = false
                failure(error)
            }
        }
    }

    private func failure(_ error: Error) {
        let reason = (error as? UpdateError)?.errorDescription ?? UpdateError.download.errorDescription!
        panel.display(title: "Couldn’t complete the update", versions: "Installed  \(version)",
                      text: reason, detail: "You can retry from Check for Updates.")
    }
}
