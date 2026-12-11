import Foundation

public enum Browser: String, Codable, CaseIterable, Sendable {
    /// `flotilla` is a document workspace, not a browser: its windows are its profiles (`Flotilla`).
    /// `cooee` joins Google Meet calls in per-account profiles (`Cooee`).
    case chrome, chromium, firefox, safari, flotilla, cooee

    /// Whether this browser opens Google Meet links and nothing else: cooee. The one home of that
    /// rule; `RouterState.routesToCooee` decides when a link goes to it.
    public var opensOnlyMeet: Bool { self == .cooee }

    /// Whether the user pins this browser's targets to the strip. A Meet-only browser's never are:
    /// a Meet link's strip is `RouterState.meetStrip`.
    public var isPinnable: Bool { !opensOnlyMeet }

    public var displayName: String {
        switch self {
        case .chrome: "Chrome"
        case .chromium: "Chromium"
        case .firefox: "Firefox"
        case .safari: "Safari"
        case .flotilla: "flotilla"
        case .cooee: "cooee"
        }
    }

    public var bundleID: String {
        switch self {
        case .chrome: "com.google.Chrome"
        case .chromium: "org.chromium.Chromium"
        case .firefox: "org.mozilla.firefox"
        case .safari: "com.apple.Safari"
        case .flotilla: "au.lsjc.flotilla"
        case .cooee: "au.lsjc.cooee"
        }
    }
}

public struct Target: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var browser: Browser
    public var profile: String?
    public var name: String
    public var email: String?
    /// The tile tint, a CSS hex colour: a flotilla window's own colour, refreshed by discovery.
    public var colour: String?

    public init(id: String, browser: Browser, profile: String?, name: String, email: String?, colour: String? = nil) {
        self.id = id
        self.browser = browser
        self.profile = profile
        self.name = name
        self.email = email
        self.colour = colour
    }

    /// `colour` as red, green and blue in 0...1; nil without one or when it isn't `#rrggbb`.
    public var tint: (red: Double, green: Double, blue: Double)? {
        guard let colour, colour.count == 7, colour.first == "#",
              colour.dropFirst().allSatisfy(\.isHexDigit),
              let value = UInt32(colour.dropFirst(), radix: 16) else { return nil }
        func channel(_ shift: UInt32) -> Double { Double((value >> shift) & 0xFF) / 255 }
        return (channel(16), channel(8), channel(0))
    }

    /// The line under a picker tile's name, for tiles whose short name another tile shares: the
    /// account email, else the profile folder.
    public static func tileDetails(_ strip: [Target]) -> [Target.ID: String] {
        let counts = Dictionary(grouping: strip, by: \.shortName).mapValues(\.count)
        var details: [Target.ID: String] = [:]
        for target in strip where counts[target.shortName, default: 0] > 1 {
            details[target.id] = target.email ?? target.profile ?? target.browser.displayName
        }
        return details
    }

    /// One group per browser, in the order each browser first appears; order within a group kept.
    public static func groupedByBrowser(_ targets: [Target]) -> [[Target]] {
        var groups: [[Target]] = []
        for target in targets {
            if let index = groups.firstIndex(where: { $0.first?.browser == target.browser }) {
                groups[index].append(target)
            } else {
                groups.append([target])
            }
        }
        return groups
    }

    /// `id` and `browser` are required; a missing name is the browser's.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let browser = try c.decode(Browser.self, forKey: .browser)
        self.init(id: try c.decode(String.self, forKey: .id), browser: browser,
                  profile: try c.decodeIfPresent(String.self, forKey: .profile),
                  name: try c.decodeIfPresent(String.self, forKey: .name) ?? browser.displayName,
                  email: try c.decodeIfPresent(String.self, forKey: .email),
                  colour: try c.decodeIfPresent(String.self, forKey: .colour))
    }

    /// Joins a browser to a profile name in default target names ("Chrome · Work").
    public static let nameSeparator = " · "

    /// The name without a leading "<Browser> · ", for space-tight places like a picker tile.
    public var shortName: String {
        guard let range = name.range(of: Self.nameSeparator) else { return name }
        let rest = name[range.upperBound...]
        return rest.isEmpty ? name : String(rest)
    }
}

public struct DiscoveredProfile: Equatable, Sendable {
    public var browser: Browser
    public var directory: String
    public var name: String
    public var email: String?
    public var installedWebApps: Set<String>
    /// The browser's own default profile (Firefox's install default).
    public var isDefault: Bool
    /// A flotilla window's colour; the target's tile tint.
    public var colour: String?

    public init(browser: Browser, directory: String, name: String, email: String?, installedWebApps: Set<String>,
                isDefault: Bool = false, colour: String? = nil) {
        self.browser = browser
        self.directory = directory
        self.name = name
        self.email = email
        self.installedWebApps = installedWebApps
        self.isDefault = isDefault
        self.colour = colour
    }

    /// The id of the target this profile becomes.
    public var targetID: Target.ID { "\(browser.rawValue)|\(directory)" }
}
