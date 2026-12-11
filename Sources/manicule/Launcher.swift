import AppKit
import ManiculeCore
import os

final class Launcher {
    private static let log = Logger(subsystem: "com.lockyc.manicule", category: "launch")

    enum Mode: Equatable {
        /// Run the command as a child process.
        case process
        /// Open the app bundle through Launch Services with the command's arguments.
        case openApplication(URL)
    }

    /// The app bundle whose binary the command runs, or nil for a command such as `open`.
    static func appBundle(of command: LaunchCommand) -> URL? {
        guard let range = command.executable.range(of: ".app/Contents/MacOS/") else { return nil }
        return URL(fileURLWithPath: String(command.executable[..<command.executable.index(range.lowerBound, offsetBy: 4)]))
    }

    /// A browser's binary hands a URL to the running instance; when the browser isn't running,
    /// that binary would become Manicule's child, so Launch Services starts it instead.
    static func mode(for command: LaunchCommand, appRunning: Bool) -> Mode {
        guard let app = appBundle(of: command), !appRunning else { return .process }
        return .openApplication(app)
    }

    /// Starts the command without waiting for it; the browser outlives us. A binary's handoff
    /// leaves the browser where it was, so the browser is brought forward once the handoff exits.
    /// `label` names the target in the log.
    func run(_ command: LaunchCommand, label: String) throws {
        let app = Self.appBundle(of: command)
        let running = app.map { url in
            NSWorkspace.shared.runningApplications.contains { $0.bundleURL?.standardizedFileURL == url.standardizedFileURL }
        } ?? false
        let start = ContinuousClock.now
        let mode = Self.mode(for: command, appRunning: running)
        if let app {
            Self.log.notice("""
                \(label, privacy: .public): \(String(describing: mode), privacy: .public), \
                running=\(running, privacy: .public), \(Self.windows(of: app), privacy: .public)
                """)
        }
        switch mode {
        case .process:
            let process = Process()
            process.executableURL = URL(fileURLWithPath: command.executable)
            process.arguments = command.arguments
            process.terminationHandler = { process in
                let status = process.terminationStatus
                Self.log.notice("""
                    \(label, privacy: .public): \(URL(fileURLWithPath: command.executable).lastPathComponent, privacy: .public) \
                    exited \(status, privacy: .public) after \(Self.ms(since: start), privacy: .public), \
                    \(app.map(Self.windows(of:)) ?? "", privacy: .public)
                    """)
                guard let app, status == 0 else { return }
                DispatchQueue.main.async { Self.bringForward(app, label: label) }
            }
            try process.run()
        case .openApplication(let app):
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.arguments = command.arguments
            NSWorkspace.shared.openApplication(at: app, configuration: configuration) { _, error in
                if let error {
                    Self.log.error("\(label, privacy: .public): starting \(app.lastPathComponent, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
                } else {
                    Self.log.notice("\(label, privacy: .public): started \(app.lastPathComponent, privacy: .public) in \(Self.ms(since: start), privacy: .public)")
                }
            }
        }
    }

    /// Opening a running app through Launch Services activates it. A plain open also sends the
    /// app the Dock-click reopen event, and a browser with no window on screen (all minimized, or
    /// on another Space) answers it with a new window. An open that carries an event of its own
    /// sends that event in place of the reopen; this one is Manicule's, which no browser handles.
    static func bringForwardConfiguration() -> NSWorkspace.OpenConfiguration {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.appleEvent = NSAppleEventDescriptor(
            eventClass: AEEventClass(0x6D6E_636C), // 'mncl'
            eventID: AEEventID(0x6E6F_6F70), // 'noop'
            targetDescriptor: nil,
            returnID: AEReturnID(kAutoGenerateReturnID),
            transactionID: AETransactionID(kAnyTransactionID))
        return configuration
    }

    private static func bringForward(_ app: URL, label: String) {
        NSWorkspace.shared.openApplication(at: app, configuration: bringForwardConfiguration()) { running, error in
            if let error {
                log.error("\(label, privacy: .public): bringing \(app.lastPathComponent, privacy: .public) forward failed: \(error.localizedDescription, privacy: .public)")
            } else {
                log.notice("\(label, privacy: .public): \(app.lastPathComponent, privacy: .public) active=\(running?.isActive ?? false, privacy: .public)")
            }
            // A window the browser opens in answer to the activation appears after the open returns.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                log.notice("\(label, privacy: .public): after bringing forward, \(windows(of: app), privacy: .public)")
            }
        }
    }

    /// The app's normal windows: all of them (minimized and on other Spaces too), and those on
    /// the current Space. Taken at each launch step, it shows which step opened a window.
    static func windows(of app: URL) -> String {
        let pids = Set(NSWorkspace.shared.runningApplications
            .filter { $0.bundleURL?.standardizedFileURL == app.standardizedFileURL }
            .map(\.processIdentifier))
        func count(_ option: CGWindowListOption) -> Int {
            let info = CGWindowListCopyWindowInfo(option, kCGNullWindowID) as? [[String: Any]] ?? []
            return info.filter { window in
                guard let pid = window[kCGWindowOwnerPID as String] as? pid_t, pids.contains(pid),
                      window[kCGWindowLayer as String] as? Int == 0,
                      let bounds = window[kCGWindowBounds as String] as? [String: Double] else { return false }
                return (bounds["Height"] ?? 0) > 200
            }.count
        }
        return "windows=\(count(.optionAll)) onThisSpace=\(count(.optionOnScreenOnly))"
    }

    private static func ms(since start: ContinuousClock.Instant) -> String {
        let d = ContinuousClock.now - start
        return "\(d.components.seconds * 1000 + d.components.attoseconds / 1_000_000_000_000_000)ms"
    }
}
