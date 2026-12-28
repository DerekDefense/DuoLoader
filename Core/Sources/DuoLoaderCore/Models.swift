import Foundation

/// One file that can be put on a device.
public struct Build: Codable, Hashable, Sendable, Identifiable {
    /// GitHub gives every uploaded file its own number, so replacing a file under the same tag makes a new build.
    public var id: String
    public var file: String
    /// The tag of its release, or nil for a local file.
    public var tag: String?
    public var date: Date
    public var prerelease = false
    public var notes: String?
    public var size: Int = 0
    public var sha256: String?
    public var download: URL?
    /// Known once the file has been looked into.
    public var facts: IPAFacts?

    public init(id: String, file: String, tag: String? = nil, date: Date, prerelease: Bool = false, notes: String? = nil, size: Int = 0, sha256: String? = nil, download: URL? = nil, facts: IPAFacts? = nil) {
        self.id = id; self.file = file; self.tag = tag; self.date = date; self.prerelease = prerelease
        self.notes = notes; self.size = size; self.sha256 = sha256; self.download = download; self.facts = facts
    }

    /// GitHub's page doesn't give a file's number, so a build that was found there has another id. Then the checksum tells,
    /// or for old files, which have none, that the same address had it at nearly the same time.
    func isSame(as other: Build) -> Bool {
        if id == other.id { return true }
        if let sha256, let sum = other.sha256 { return sha256 == sum }
        return download != nil && download == other.download && abs(date.timeIntervalSince(other.date)) < 60
    }
    /// What a build is remembered by when it's skipped.
    var marks: [String] { [id] + (sha256.map { [$0] } ?? []) }

    /// What people call it: the version inside when it's known, the tag until then. The file of a prerelease has only the number of the
    /// version it leads to, 1.3.0, so a prerelease goes by its release's own name, 1.3.0-beta.1.
    public var title: String {
        guard let tag else { return facts?.version ?? file }
        let bare = tag.lowercased().hasPrefix("v") && tag.dropFirst().first?.isNumber == true ? String(tag.dropFirst()) : tag
        guard let facts else { return bare }
        guard prerelease else { return facts.version }
        if bare.first?.isNumber == true { return bare }
        // A tag can have a word in front, as in app-1.3.0-beta.1, or be only a word, such as nightly.
        let number = "(?<![0-9.])" + NSRegularExpression.escapedPattern(for: facts.version) + "(?![0-9])"
        return bare.range(of: number, options: .regularExpression).map { String(bare[$0.lowerBound...]) } ?? "\(facts.version) (\(bare))"
    }
}

/// What an IPA says about itself.
public struct IPAFacts: Codable, Hashable, Sendable {
    public var bundleID: String
    public var name: String
    public var version: String
    public var number: String
    public var minimumOS: String?
    /// 1 is iPhone, 2 is iPad.
    public var families: [Int]
    /// Watch apps aren't supported yet, so the one inside is left out.
    public var hasWatchApp = false

    /// App groups its code mentions while the file isn't signed, so that nothing says it may use them.
    public var unclaimedGroups: [String]?

    public init(bundleID: String, name: String, version: String, number: String, minimumOS: String? = nil, families: [Int] = [1, 2], hasWatchApp: Bool = false) {
        self.bundleID = bundleID; self.name = name; self.version = version; self.number = number
        self.minimumOS = minimumOS; self.families = families; self.hasWatchApp = hasWatchApp
    }
}

public enum Source: Codable, Hashable, Sendable {
    case github(owner: String, name: String)
    case folder(path: String)
    /// A single file, with nothing to watch.
    case file(path: String)

    public var title: String {
        switch self {
        case .github(let owner, let name): "\(owner)/\(name)"
        case .folder(let path), .file(let path): URL(fileURLWithPath: path).lastPathComponent
        }
    }
}

public enum Policy: String, Codable, CaseIterable, Sendable {
    case tell, ready, install
}

/// An app's own name and picture, chosen by the person.
public struct Look: Codable, Hashable, Sendable {
    public var name: String?
    /// File name of the finished 1024 pixel picture, in the Icons folder.
    public var icon: String?
    /// How the picture was placed, so it can be adjusted later.
    public var placing: Placing?

    public init(name: String? = nil, icon: String? = nil, placing: Placing? = nil) { self.name = name; self.icon = icon; self.placing = placing }
    public static let original = Look()
    /// What ends up on the device. How the picture was placed doesn't.
    public func sameOnDevice(as other: Look) -> Bool { name == other.name && icon == other.icon }
}

public struct Placing: Codable, Hashable, Sendable {
    public var picture: String
    public var zoom: Double
    public var x: Double
    public var y: Double
    /// Red, green and blue behind a picture that doesn't fill the square.
    public var backdrop: [Double]
    public init(picture: String, zoom: Double = 1, x: Double = 0, y: Double = 0, backdrop: [Double] = [1, 1, 1]) {
        self.picture = picture; self.zoom = zoom; self.x = x; self.y = y; self.backdrop = backdrop
    }
}

public struct Device: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var udid: String
    public var name: String
    public var model: String
    public var isPad: Bool
    public var system: String
    public var developerMode: Bool
    public var paired: Bool
    public init(id: String, udid: String, name: String, model: String, isPad: Bool, system: String, developerMode: Bool = true, paired: Bool = true) {
        self.id = id; self.udid = udid; self.name = name; self.model = model; self.isPad = isPad
        self.system = system; self.developerMode = developerMode; self.paired = paired
    }
}

public struct Team: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var free: Bool?
    public init(id: String, name: String, free: Bool?) { self.id = id; self.name = name; self.free = free }
}

/// What makes a signature end. It's whichever of the two is over first.
public enum Ending: String, Codable, Sendable {
    /// Apple's permission for the app, which is the provisioning profile. Renewing gets a new one.
    case permission
    /// The certificate it's signed with, which lives for a year. Renewing moves the end only once there is a newer certificate.
    case certificate
}

/// What someone, or a rule they chose, wants on a device and doesn't have yet. There is never more than one for an app on a
/// device, so a newer build takes the place of an older one instead of queueing behind it.
public struct Want: Codable, Hashable, Sendable {
    public enum Reason: String, Codable, Sendable { case install, update, renew, look }
    public var build: Build
    public var reason: Reason
    /// Nobody clicked: a rule or a renewal did this.
    public var automatic: Bool
    /// They picked this very build, so a newer one mustn't replace it.
    public var exact: Bool
    public init(build: Build, reason: Reason, automatic: Bool = false, exact: Bool = false) {
        self.build = build; self.reason = reason; self.automatic = automatic; self.exact = exact
    }
}

/// Written down just before Apple's tool is asked to install, so that after a dropped connection or a crash
/// DuoLoader can work out from the device whether it happened.
public struct Attempt: Codable, Hashable, Sendable {
    public var build: Build
    public var look: Look
    public var placeBefore: String?
    public var until: Date
    public var issued: Date
    public var team: String
    public var ends: Ending?
}

/// An update that can't go on yet. It steps aside while the copy that's there is renewed, and comes back afterwards.
public struct Held: Codable, Hashable, Sendable {
    public var want: Want
    public var trouble: Trouble?
}

/// An app on one device.
public struct Copy: Codable, Hashable, Sendable {
    public var device: String
    /// What is really there, as last seen. nil when it isn't.
    public var build: Build?
    public var look = Look.original
    public var until: Date?
    /// Which of the two dates `until` is. nil for a copy from before DuoLoader wrote it down.
    public var ends: Ending?
    public var issued: Date?
    public var team: String?
    public var installed: Date?
    /// They agreed to replace a copy that DuoLoader didn't install, although data it shares might not survive.
    public var mayReplace: Bool?
    /// The device has listed this copy itself. Until then, its absence from a list says nothing.
    public var seen: Bool?
    public var want: Want?
    public var held: Held?
    public var attempt: Attempt?
    public var trouble: Trouble?
    public var retryAt: Date?
    /// No renewing before this, because it didn't help the last time or was cancelled. Kept apart from `retryAt`, which belongs to the want.
    public var renewAfter: Date?
    public var tries = 0
    /// Told about signing running out, for this expiry.
    public var warned: Date?
    public init(device: String, want: Want? = nil) { self.device = device; self.want = want }
}

public struct Event: Codable, Hashable, Sendable, Identifiable {
    public var id = UUID()
    public var date: Date
    public var text: String
}

public struct ManagedApp: Codable, Hashable, Sendable, Identifiable {
    public var id = UUID()
    public var bundleID: String
    public var originalName: String
    public var source: Source
    /// The file they chose last, which says which file they mean in a later release.
    public var chosenFile: String
    public var chosenTag: String?
    public var wasOnlyFile: Bool
    public var prereleases = false
    public var policy = Policy.ready
    public var look = Look.original
    public var copies: [Copy] = []
    /// The newest build they could have.
    public var latest: Build
    /// When GitHub last answered for it.
    public var checked: Date?
    /// Something about its source that needs them: a file to pick, a repository that's gone.
    public var trouble: Trouble?
    /// Files to choose between when it isn't clear which one is theirs.
    public var choices: [Build] = []
    /// Builds they decided against.
    public var skipped: [String] = []
    func hasSkipped(_ build: Build) -> Bool { build.marks.contains(where: skipped.contains) }
    /// Capabilities Apple wouldn't give this account, which they agreed to leave out.
    public var plainRights = false
    public var history: [Event] = []

    public init(bundleID: String, originalName: String, source: Source, chosenFile: String, chosenTag: String? = nil, wasOnlyFile: Bool, latest: Build) {
        self.bundleID = bundleID; self.originalName = originalName; self.source = source
        self.chosenFile = chosenFile; self.chosenTag = chosenTag; self.wasOnlyFile = wasOnlyFile; self.latest = latest
    }
    public var name: String { look.name ?? originalName }
}

public struct Settings: Codable, Hashable, Sendable {
    public enum Renewal: String, Codable, CaseIterable, Sendable { case automatic, remind }
    /// Minutes between looks at GitHub.
    public var every = 60
    public var renewal = Renewal.automatic
    public var team: String?
    public var ownAppsNoticeSeen = false
    public init() {}
}

struct Saved: Codable {
    var apps: [ManagedApp] = []
    var devices: [Device] = []
    var settings = Settings()
    var lastCheck: Date?
    /// Devices where a free account's certificate has been trusted, so that it's explained only once.
    var trusted: Set<String> = []
}

public enum Activity: Hashable, Sendable {
    case preparing, downloading(Double), signing, installing, checking
}
