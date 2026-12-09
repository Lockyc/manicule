import XCTest
import ManiculeCore
@testable import manicule

final class LauncherTests: FocusGuardedTestCase {
    private let firefox = LaunchCommand(executable: "/Apps/Firefox.app/Contents/MacOS/firefox",
                                        arguments: ["--profile", "/p", "--new-tab", "https://example.com"])

    private let chrome = LaunchCommand(executable: "/Apps/Google Chrome.app/Contents/MacOS/Google Chrome",
                                       arguments: ["--profile-directory=Default", "https://example.com"])

    /// A cold browser started as Manicule's child would die with it; Launch Services owns it instead.
    func testColdBrowserOpensThroughLaunchServices() {
        XCTAssertEqual(Launcher.mode(for: firefox, appRunning: false),
                       .openApplication(URL(fileURLWithPath: "/Apps/Firefox.app")))
        XCTAssertEqual(Launcher.mode(for: chrome, appRunning: false),
                       .openApplication(URL(fileURLWithPath: "/Apps/Google Chrome.app")))
    }

    func testRunningBrowserTakesTheBinaryHandOff() {
        XCTAssertEqual(Launcher.mode(for: firefox, appRunning: true), .process)
        XCTAssertEqual(Launcher.mode(for: chrome, appRunning: true), .process)
    }

    func testOpenCommandsRunAsTheyAre() {
        let safari = LaunchCommand(executable: "/usr/bin/open", arguments: ["-a", "Safari", "https://example.com"])
        XCTAssertEqual(Launcher.mode(for: safari, appRunning: false), .process)
        XCTAssertNil(Launcher.appBundle(of: safari))
    }

    /// Launch Services sends a running app the Dock-click reopen event unless the open carries
    /// another event, and Chrome answers a reopen with no visible window by opening a new one.
    func testBringingForwardCarriesAnEventInPlaceOfReopen() throws {
        let configuration = Launcher.bringForwardConfiguration()
        XCTAssertTrue(configuration.activates)
        let event = try XCTUnwrap(configuration.appleEvent)
        XCTAssertNotEqual(event.eventID, AEEventID(kAEReopenApplication))
    }
}
