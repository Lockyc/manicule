import Foundation

public struct LaunchCommand: Equatable, Sendable {
    public var executable: String
    public var arguments: [String]

    public init(executable: String, arguments: [String]) {
        self.executable = executable
        self.arguments = arguments
    }
}

public enum Launch {
    static let open = "/usr/bin/open"

    /// The app bundle and the binary inside it, for the browsers launched through their binary.
    static func appName(_ browser: Browser) -> String? {
        switch browser {
        case .chrome: "Google Chrome"
        case .chromium: "Chromium"
        case .firefox: "Firefox"
        case .safari, .flotilla, .cooee: nil
        }
    }

    /// The command that opens `url` in `target`. The URL is passed through unaltered; for a
    /// flotilla window or group it travels whole inside flotilla's own URL.
    /// Chrome, Chromium and Firefox are launched through their own binary, from `app` (the
    /// bundle path, `/Applications/<name>.app` when nil): it hands the URL to the instance
    /// already running and exits, where `open -na` would register a second app instance that
    /// takes the activation and leaves the browser behind other windows.
    public static func command(
        for url: URL,
        target: Target,
        installedWebApps: Set<String>,
        app: String? = nil,
        firefoxRoot: String = ProfileDiscovery.folder(of: .firefox, home: URL(fileURLWithPath: NSHomeDirectory()))!.path
    ) -> LaunchCommand {
        let link = url.absoluteString
        let binary = appName(target.browser).map { name in
            (app ?? "/Applications/\(name).app") + "/Contents/MacOS/" + (target.browser == .firefox ? "firefox" : name)
        } ?? ""
        switch target.browser {
        case .safari:
            return LaunchCommand(executable: open, arguments: ["-a", "Safari", link])
        case .flotilla:
            return LaunchCommand(executable: open,
                                 arguments: ["-b", target.browser.bundleID, Flotilla.openURL(url, target: target) ?? link])
        case .cooee:
            return LaunchCommand(executable: open,
                                 arguments: ["-b", target.browser.bundleID, Cooee.joinURL(url, target: target)])
        case .firefox:
            var args: [String] = []
            if let profile = target.profile, !profile.isEmpty {
                args += ["--profile", firefoxRoot + "/" + profile]
            }
            args += ["--new-tab", link]
            return LaunchCommand(executable: binary, arguments: args)
        case .chrome, .chromium:
            var args = profileArgument(target)
            if let webApp = GoogleLink(url: url)?.webApp, installedWebApps.contains(webApp.chromeAppID) {
                args += ["--app-id=" + webApp.chromeAppID, "--app-launch-url-for-shortcuts-menu-item=" + link]
            } else {
                args.append(link)
            }
            return LaunchCommand(executable: binary, arguments: args)
        }
    }

    /// Opens the installed web app itself, without a document. A generated launcher runs this
    /// from a shell script with nothing to check whether Chrome is running, so it goes through
    /// `open -na`: Chrome's binary run there would become the launcher's own process.
    public static func webAppCommand(app: WebApp, target: Target) -> LaunchCommand {
        LaunchCommand(executable: open,
                      arguments: ["-na", appName(target.browser)!, "--args"]
                        + profileArgument(target) + ["--app-id=" + app.chromeAppID])
    }

    private static func profileArgument(_ target: Target) -> [String] {
        guard let profile = target.profile, !profile.isEmpty else { return [] }
        return ["--profile-directory=" + profile]
    }
}
