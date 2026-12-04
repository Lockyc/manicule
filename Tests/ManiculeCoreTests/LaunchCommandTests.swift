import XCTest
@testable import ManiculeCore

final class LaunchCommandTests: XCTestCase {
    private let docsID = "mpnpojknpmmopombnjdcgaaiekajbnjb"
    private func target(_ b: Browser, _ p: String?) -> Target {
        Target(id: "t", browser: b, profile: p, name: "n", email: nil)
    }

    func testChromeProfileTab() {
        let c = Launch.command(for: URL(string: "https://example.com/a?b=1")!, target: target(.chrome, "Profile 3"), installedWebApps: [])
        XCTAssertEqual(c, LaunchCommand(executable: "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
                                        arguments: ["--profile-directory=Profile 3", "https://example.com/a?b=1"]))
    }

    func testChromeRunsFromTheInstalledApp() {
        let c = Launch.command(for: URL(string: "https://example.com")!, target: target(.chrome, nil), installedWebApps: [],
                               app: "/Apps/Chrome.app")
        XCTAssertEqual(c, LaunchCommand(executable: "/Apps/Chrome.app/Contents/MacOS/Google Chrome",
                                        arguments: ["https://example.com"]))
    }

    func testChromeDocInInstalledWebApp() {
        let u = "https://docs.google.com/document/d/abc/edit"
        let t = target(.chrome, "Profile 3")
        XCTAssertEqual(Launch.command(for: URL(string: u)!, target: t, installedWebApps: [docsID]).arguments,
            ["--profile-directory=Profile 3", "--app-id=" + docsID, "--app-launch-url-for-shortcuts-menu-item=" + u])
        XCTAssertEqual(Launch.command(for: URL(string: u)!, target: t, installedWebApps: []).arguments,
            ["--profile-directory=Profile 3", u])
    }

    func testChromiumUsesChromiumApp() {
        let c = Launch.command(for: URL(string: "https://example.com")!, target: target(.chromium, "Default"), installedWebApps: [])
        XCTAssertEqual(c.executable, "/Applications/Chromium.app/Contents/MacOS/Chromium")
    }

    func testFirefoxProfile() {
        let u = URL(string: "https://example.com")!
        let c = Launch.command(for: u, target: target(.firefox, "Profiles/x.default-release"), installedWebApps: [],
                               app: "/Apps/Firefox.app", firefoxRoot: "/Support/Firefox")
        XCTAssertEqual(c, LaunchCommand(executable: "/Apps/Firefox.app/Contents/MacOS/firefox", arguments:
            ["--profile", "/Support/Firefox/Profiles/x.default-release", "--new-tab", "https://example.com"]))
        let n = Launch.command(for: u, target: target(.firefox, nil), installedWebApps: [],
                               app: "/Apps/Firefox.app", firefoxRoot: "/Support/Firefox")
        XCTAssertEqual(n.arguments, ["--new-tab", "https://example.com"])
    }

    func testSafari() {
        let c = Launch.command(for: URL(string: "https://example.com")!, target: target(.safari, nil), installedWebApps: [])
        XCTAssertEqual(c, LaunchCommand(executable: "/usr/bin/open", arguments: ["-a", "Safari", "https://example.com"]))
    }

    func testFlotillaByBundleID() {
        let c = Launch.command(for: URL(string: "https://drive.google.com/drive/folders/x")!, target: target(.flotilla, nil),
                               installedWebApps: [])
        XCTAssertEqual(c, LaunchCommand(executable: "/usr/bin/open",
                                        arguments: ["-b", "au.lsjc.flotilla", "https://drive.google.com/drive/folders/x"]))
    }

    func testCooeeOpensByBundleIDWithJoinURL() {
        let url = URL(string: "https://meet.google.com/abc-defg-hij")!
        let t = Target(id: Cooee.profileID("work"), browser: .cooee, profile: nil, name: "x", email: nil)
        XCTAssertEqual(Launch.command(for: url, target: t, installedWebApps: []),
                       LaunchCommand(executable: "/usr/bin/open",
                                     arguments: ["-b", "au.lsjc.cooee", Cooee.joinURL(url, target: t)]))
    }

    func testGroupLinkSurvivesEncoding() {
        let url = URL(string: "https://docs.google.com/document/d/A/edit?usp=sharing&x=1+b#heading=h.1")!
        let group = Flotilla.groupTargets([FlotillaWindow(title: "Book Club", colour: nil, groups: ["Bulletins"])])[0]
        XCTAssertEqual(Launch.command(for: url, target: group, installedWebApps: []), LaunchCommand(
            executable: "/usr/bin/open",
            arguments: ["-b", "au.lsjc.flotilla",
                        "flotilla://open?window=Book%20Club&group=Bulletins&url=https%3A%2F%2Fdocs.google.com%2Fdocument%2Fd%2FA%2Fedit%3Fusp%3Dsharing%26x%3D1%2Bb%23heading%3Dh.1"]))
    }

    func testFlotillaWindowGetsNoGroup() {
        let window = Target(id: Flotilla.windowID("A&B"), browser: .flotilla, profile: nil, name: "n", email: nil)
        XCTAssertEqual(Launch.command(for: URL(string: "https://example.com/")!, target: window, installedWebApps: []).arguments,
                       ["-b", "au.lsjc.flotilla", "flotilla://open?window=A%26B&url=https%3A%2F%2Fexample.com%2F"])
    }

    func testFlotillaIdNamingNoWindowGetsThePlainLink() {
        let malformed = Target(id: "flotilla|%ZZ|g", browser: .flotilla, profile: nil, name: "n", email: nil)
        XCTAssertEqual(Launch.command(for: URL(string: "https://example.com/")!, target: malformed, installedWebApps: []).arguments,
                       ["-b", "au.lsjc.flotilla", "https://example.com/"])
    }

    func testWebAppCommand() {
        XCTAssertEqual(Launch.webAppCommand(app: .docs, target: target(.chrome, "Profile 3")).arguments,
            ["-na", "Google Chrome", "--args", "--profile-directory=Profile 3", "--app-id=" + docsID])
    }
}
