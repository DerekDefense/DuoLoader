import Foundation

/// Where DuoLoader keeps things. All of it stays on this Mac.
public struct Folders: Sendable {
    public var home: URL
    public init(home: URL) { self.home = home }
    public static var standard: Folders {
        Folders(home: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("DuoLoader"))
    }
    var library: URL { home.appendingPathComponent("Library.json") }
    /// The original files, never written to again once they're here.
    var builds: URL { home.appendingPathComponent("Builds") }
    public var icons: URL { home.appendingPathComponent("Icons") }
    var profiles: URL { home.appendingPathComponent("Profiles") }
    /// Copies being changed and signed. Everything in here can be made again.
    var work: URL { home.appendingPathComponent("Work") }

    /// What was chosen about DuoLoader's own updates, and the folder where a new DuoLoader is unpacked.
    var updates: URL { home.appendingPathComponent("Updates.json") }
    var update: URL { home.appendingPathComponent("Update") }

    func make() {
        for folder in [builds, icons, profiles, work] { try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]) }
    }
    static func safe(_ name: String) -> String { String(name.map { $0.isLetter && $0.isASCII || $0.isNumber && $0.isASCII || "-.".contains($0) ? $0 : "_" }) }
    func file(of build: Build) -> URL { builds.appendingPathComponent(Self.safe(build.id) + ".ipa") }
    public func originalIcon(of app: ManagedApp) -> URL { icons.appendingPathComponent("original-\(app.id.uuidString).png") }
    public func icon(_ name: String) -> URL { icons.appendingPathComponent(Self.safe(name)) }
}
