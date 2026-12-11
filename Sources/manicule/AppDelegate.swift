import AppKit
import ManiculeCore
import os
import Sparkle

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private static let log = Logger(subsystem: "com.lockyc.manicule", category: "app")

    private let model: AppModel
    private let launcher = Launcher()
    private let picker = PickerPanel()
    private var queue = LinkQueue()
    private var statusItem: StatusItemController?
    private var settings: SettingsWindowController?
    private var updater: SPUStandardUpdaterController?

    override init() {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        model = AppModel(store: ConfigStore(directory: support.appendingPathComponent("Manicule")))
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = MainMenu.make()
        updater = Updater.make()
        statusItem = StatusItemController(
            recent: { [unowned self] in
                let state = model.routerState
                return RecentItem.items(from: model.config) { model.targetName($0, in: state) }
            },
            openAgain: { [unowned self] entry in
                receive(IncomingLink(url: entry.url, sourceApp: entry.sourceApp, receivedAt: Date()))
            },
            showSettings: { [unowned self] in showSettings() },
            updater: updater)
        // After launch completes, so the pictures' file reads don't hold it up.
        DispatchQueue.main.async { [unowned self] in
            let state = model.routerState
            ProfileIcon.prewarm(state.pickerTargets + state.meetStrip)
        }
    }

    func showSettings() {
        if settings == nil { settings = SettingsWindowController(model: model) }
        settings?.show()
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSAppleEventManager.shared().setEventHandler(
            self, andSelector: #selector(handleGetURL(_:replyEvent:)),
            forEventClass: AEEventClass(kInternetEventClass), andEventID: AEEventID(kAEGetURL))
    }

    @objc func handleGetURL(_ event: NSAppleEventDescriptor, replyEvent: NSAppleEventDescriptor) {
        let string = event.paramDescriptor(forKeyword: keyDirectObject)?.stringValue ?? ""
        guard let url = URL(string: string) else {
            Self.log.error("ignored a link that isn't a URL: \(string, privacy: .private)")
            return
        }
        accept(url, from: event)
    }

    /// HTML files opened with Manicule (it is listed as their viewer as the default browser).
    func application(_ application: NSApplication, open urls: [URL]) {
        let event = NSAppleEventManager.shared().currentAppleEvent
        for url in urls { accept(url, from: event) }
    }

    private func accept(_ url: URL, from event: NSAppleEventDescriptor?) {
        guard IncomingLink.isHandled(url) else {
            Self.log.error("ignored a \(url.scheme ?? "scheme-less", privacy: .public) link: \(url.absoluteString, privacy: .private)")
            return
        }
        var source: String?
        if let pid = event?.attributeDescriptor(forKeyword: keySenderPIDAttr)?.int32Value {
            source = NSRunningApplication(processIdentifier: pid_t(pid))?.bundleIdentifier
        }
        receive(IncomingLink(url: url, sourceApp: source, receivedAt: Date()))
    }

    private func receive(_ link: IncomingLink) {
        switch Router.decide(link, state: model.routerState) {
        case .open(let target, let reason):
            open(link, in: target, why: describe(reason))
            model.config.recordOutcome(link, target: target.id)
        case .pick(let preselected):
            if queue.enqueue(link) { present(link, preselected: preselected) }
        }
    }

    private func present(_ link: IncomingLink, preselected: Target.ID?) {
        let layout = Router.pickerLayout(link, state: model.routerState)
        picker.show(link, strip: layout.strip, more: layout.more, preselected: preselected) { [weak self] action in
            self?.finish(link, action)
        }
    }

    private func finish(_ link: IncomingLink, _ action: PickerAction) {
        switch action {
        case .open(let id, let always):
            // Launch first: recording saves the config, which the link shouldn't wait on.
            let state = model.routerState
            if let target = state.target(id) {
                open(link, in: target, why: always ? "picked, always" : "picked")
            } else {
                Self.log.error("picked target \(id, privacy: .public) can't open on this Mac")
            }
            model.config.recordPick(link, target: id, named: model.targetName(id, in: state), always: always)
            model.config.recordOutcome(link, target: id)
        case .copy(let url):
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(url.absoluteString, forType: .string)
            model.config.recordOutcome(link, target: nil)
        case .cancel:
            model.config.recordOutcome(link, target: nil)
        }
        showNext()
    }

    /// Advances the queue; a waiting link that now routes without the picker (a rule was just
    /// made) opens directly instead of being shown.
    private func showNext() {
        var next = queue.resolveCurrent()
        while let link = next {
            switch Router.decide(link, state: model.routerState) {
            case .pick(let preselected):
                present(link, preselected: preselected)
                return
            case .open(let target, let reason):
                open(link, in: target, why: describe(reason))
                model.config.recordOutcome(link, target: target.id)
                next = queue.resolveCurrent()
            }
        }
    }

    /// What decided a link without the picker, for the launch line: the rule by title and id, or
    /// the account email in the URL.
    private func describe(_ reason: Reason) -> String {
        switch reason {
        case .accountEmail: return "account email"
        case .rule(let id):
            let title = model.config.rules.first { $0.id == id }?.title ?? "?"
            return "rule \(title) (\(id.uuidString))"
        }
    }

    /// Launches `link` in `target`, logging `why` it went there.
    private func open(_ link: IncomingLink, in target: Target, why: String) {
        Self.log.info("open in \(target.name, privacy: .public): \(why, privacy: .public)")
        let apps = model.discovered
            .first { $0.browser == target.browser && ($0.directory == (target.profile ?? "")) }?
            .installedWebApps ?? []
        let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: target.browser.bundleID)?.path
        let command = Launch.command(for: link.url, target: target, installedWebApps: apps, app: app)
        do { try launcher.run(command, label: target.name) } catch {
            Self.log.error("launch failed for \(target.name, privacy: .public): \(error.localizedDescription, privacy: .public)")
        }
    }
}
