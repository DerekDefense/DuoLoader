import Foundation
import Observation

/// New versions of DuoLoader itself. It looks on GitHub once a day, tells when there is one, and after a yes puts the new app in this one's
/// place and opens it. Nothing is ever installed without that yes.
@MainActor @Observable public final class Updater {
    public struct Version: Hashable, Sendable {
        public var number: String
        public var prerelease: Bool
        /// What changed, without the part about installing and checksums that every release page has.
        public var summary: String
        public var page: URL
        var build: Build
    }

    public enum Stage: Hashable, Sendable {
        case resting, downloading(Double), checking
        /// The new app is here, but something is being put on a device just now.
        case waiting
        /// The new app is in place, and is about to be opened.
        case opening
    }

    public enum Problem: Error, Hashable, Sendable {
        case github(Trouble), damaged(String), needsNewerSystem(String)
        /// macOS runs an app that was never moved out of the Downloads folder from a place of its own, where it can't be replaced.
        case notMovedYet
        /// macOS or the folder doesn't let DuoLoader replace itself. The new app is kept, to be dragged there by hand.
        case notAllowed(URL)
    }

    /// Kept in a file of its own, so that an older DuoLoader can still read everything else.
    struct Choice: Codable, Hashable {
        var looks = true, prereleases = false
        var skipped: String?, told: String?, from: String?
        var lastLook: Date?
        init() {}
        init(from decoder: Decoder) throws {
            let saved = try decoder.container(keyedBy: CodingKeys.self)
            looks = try saved.decodeIfPresent(Bool.self, forKey: .looks) ?? true
            prereleases = try saved.decodeIfPresent(Bool.self, forKey: .prereleases) ?? false
            skipped = try saved.decodeIfPresent(String.self, forKey: .skipped)
            told = try saved.decodeIfPresent(String.self, forKey: .told)
            from = try saved.decodeIfPresent(String.self, forKey: .from)
            lastLook = try saved.decodeIfPresent(Date.self, forKey: .lastLook)
        }
    }

    /// The app that is running: where it is, what it calls itself, and the macOS it runs on.
    public struct Myself: Sendable {
        public var app: URL, identifier: String, number: String, system: String
        /// The public half of the key that releases are signed with.
        public var key: String
        public init(app: URL, identifier: String, number: String, system: String, key: String) { self.app = app; self.identifier = identifier; self.number = number; self.system = system; self.key = key }
    }

    public let myself: Myself
    /// The newest version, if it's newer than this one. Also when they chose to skip it.
    public private(set) var found: Version?
    public private(set) var looking = false
    public private(set) var stage = Stage.resting
    /// Why updating stopped.
    public private(set) var problem: Problem?
    /// A newer version on GitHub that isn't signed with the right key, so it isn't offered.
    public private(set) var unsigned: String?
    /// Why the last look didn't work, if it didn't.
    public private(set) var lookTrouble: Trouble?
    /// The version before this one, right after an update.
    public private(set) var cameFrom: String?
    private var choice = Choice()

    @ObservationIgnored public var notify: (Version) -> Void = { _ in }
    /// Whether something is under way that shouldn't be cut off.
    @ObservationIgnored public var isBusy: () -> Bool = { false }
    /// Quits, and opens the app at this place.
    @ObservationIgnored public var reopen: (URL) -> Void = { _ in }
    @ObservationIgnored private let folders: Folders
    @ObservationIgnored private let tools: Toolbox
    @ObservationIgnored private let github: GitHub
    @ObservationIgnored private let now: @Sendable () -> Date
    @ObservationIgnored private var quietUntil = Date.distantPast
    @ObservationIgnored private var hasLooked = false
    @ObservationIgnored private var work: Task<Void, Never>?

    public init(myself: Myself, folders: Folders = .standard, tools: Toolbox = Toolbox(), transport: Transport = GitHubOnly(), now: @escaping @Sendable () -> Date = { Date() }) {
        self.myself = myself; self.folders = folders; self.tools = tools; self.now = now
        github = GitHub(transport: transport)
        folders.make()
        try? FileManager.default.removeItem(at: folders.update)
        if let data = try? Data(contentsOf: folders.updates), let saved = try? JSONDecoder().decode(Choice.self, from: data) { choice = saved }
        if let from = choice.from { if isVersion(from, below: myself.number) { cameFrom = from }; keep { $0.from = nil } }
    }

    private func keep(_ change: (inout Choice) -> Void) {
        change(&choice)
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try? encoder.encode(choice).write(to: folders.updates, options: .atomic)
    }

    // MARK: Looking

    /// The version to offer: nothing while there is none, or they skipped it.
    public var offer: Version? { found.flatMap { $0.number == choice.skipped ? nil : $0 } }
    public var lastLook: Date? { choice.lastLook }
    public var looksByItself: Bool { get { choice.looks } set { keep { $0.looks = newValue } } }
    public var prereleases: Bool { get { choice.prereleases } set { guard newValue != choice.prereleases else { return }; keep { $0.prereleases = newValue }; Task { await look() } } }

    public func skip() { if let found { keep { $0.skipped = found.number } } }
    /// Whether there is anything to say without being asked.
    public var isWorthShowing: Bool { offer != nil || problem != nil || cameFrom != nil || stage != .resting }
    public func seenWhatIsNew() { cameFrom = nil }

    /// Looks when it's due: as DuoLoader opens, and once a day. Called every few seconds.
    public func tick() async {
        let time = now(), last = choice.lastLook ?? .distantPast
        guard choice.looks, time >= quietUntil, !hasLooked || time >= last.addingTimeInterval(86400) || last > time else { return }
        await look(byItself: true)
    }

    /// Looks now. A version they skipped is shown again, because they asked.
    public func look() async { await look(byItself: false) }

    private func look(byItself: Bool) async {
        guard !looking, stage == .resting else { return }
        looking = true; hasLooked = true
        defer { looking = false }
        do {
            let releases = try await github.releases(owner: "DerekDefense", name: "DuoLoader") { $0 == "DuoLoader.zip" }
            var newest = Self.newest(of: releases, than: myself.number, prereleases: choice.prereleases)
            if let version = newest {
                // From here on it is the signed checksum that counts, and not the one that GitHub gives.
                let list = try await SignedList.fetch("DuoLoader", "v\(version.number)", key: myself.key, github: github, tools: tools)
                newest?.build.sha256 = list?.sums["DuoLoader.zip"]
            }
            unsigned = newest.flatMap { $0.build.sha256 == nil ? $0.number : nil }
            found = unsigned == nil ? newest : nil
            lookTrouble = nil; problem = nil
            keep { $0.lastLook = now(); if !byItself { $0.skipped = nil } }
        } catch {
            let trouble = error as? Trouble ?? Trouble(.offline)
            lookTrouble = trouble
            quietUntil = max(now().addingTimeInterval(3600), trouble.kind == .githubBusy ? Date(timeIntervalSince1970: trouble.about.flatMap(Double.init) ?? 0) : .distantPast)
        }
        guard byItself, let offer, offer.number != choice.told else { return }
        keep { $0.told = offer.number }
        notify(offer)
    }

    /// Only plain numbers count, such as v1.2.0. Anything else in the repository isn't a version of DuoLoader.
    nonisolated static func newest(of releases: [Release], than mine: String, prereleases: Bool) -> Version? {
        releases.compactMap { release -> Version? in
            guard prereleases || !release.prerelease, let build = release.files.first, release.tag.range(of: #"^v\d+\.\d+(\.\d+)?$"#, options: .regularExpression) != nil else { return nil }
            let number = String(release.tag.dropFirst())
            guard isVersion(mine, below: number) else { return nil }
            return Version(number: number, prerelease: release.prerelease, summary: summary(of: release.notes ?? ""), page: URL(string: "https://github.com/DerekDefense/DuoLoader/releases/tag/\(release.tag)")!, build: build)
        }.max { isVersion($0.number, below: $1.number) }
    }

    nonisolated static func summary(of notes: String) -> String {
        let lines = notes.replacingOccurrences(of: "\r", with: "").split(separator: "\n", omittingEmptySubsequences: false).prefix { !$0.hasPrefix("**") && !$0.hasPrefix("```") }
        return lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: Updating

    public func update() {
        guard let version = found, stage == .resting else { return }
        problem = nil; stage = .downloading(0)
        work = Task {
            do { try await install(version) } catch {
                problem = error as? Problem ?? (error as? Trouble).map(Problem.github) ?? .damaged("error: \(error.localizedDescription)")
                stage = .resting
            }
        }
    }
    /// Returns when the update has stopped, or DuoLoader is about to open again.
    public func finish() async { await work?.value }

    private func install(_ version: Version) async throws {
        guard !myself.app.path.contains("/AppTranslocation/") else { throw Problem.notMovedYet }
        let files = FileManager.default, zip = folders.update.appendingPathComponent("DuoLoader.zip"), opened = folders.update.appendingPathComponent("New")
        try? files.removeItem(at: folders.update)
        try files.createDirectory(at: opened, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try await github.download(version.build, to: zip) { [weak self] part in Task { @MainActor in if case .downloading = self?.stage { self?.stage = .downloading(part) } } }

        stage = .checking
        let size = (try? files.attributesOfItem(atPath: zip.path)[.size] as? NSNumber)?.intValue
        guard version.build.size == 0 || size == version.build.size else { throw Trouble(.offline, technical: "error: only part of the file arrived") }
        guard let expected = version.build.sha256, await IPAReader(tools: tools).digest(of: zip) == expected else { throw Problem.damaged("error: the file isn't the one that was signed") }
        guard await tools.run("ditto", "-x", "-k", zip.path, opened.path).ok else { throw Problem.damaged("error: the archive couldn't be opened") }
        try? files.removeItem(at: zip)
        let app = opened.appendingPathComponent("DuoLoader.app")
        guard let data = try? Data(contentsOf: app.appendingPathComponent("Contents/Info.plist")), let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              info["CFBundleIdentifier"] as? String == myself.identifier, info["CFBundleShortVersionString"] as? String == version.number else { throw Problem.damaged("error: it isn't DuoLoader \(version.number)") }
        guard await tools.run("codesign", "--verify", "--deep", "--strict", app.path).ok else { throw Problem.damaged("error: its signature isn't intact") }
        if let system = info["LSMinimumSystemVersion"] as? String, isVersion(myself.system, below: system) { throw Problem.needsNewerSystem(system) }

        while isBusy() { stage = .waiting; try await Task.sleep(for: .milliseconds(200)) }
        do { try Self.put(app, inPlaceOf: myself.app) } catch { throw Problem.notAllowed(app) }
        stage = .opening
        keep { $0.from = myself.number }
        reopen(myself.app)
    }

    /// The new app is brought beside the old one first, so that nothing is missing if that fails. Then two renames, which take no time.
    nonisolated static func put(_ new: URL, inPlaceOf old: URL) throws {
        let files = FileManager.default, folder = old.deletingLastPathComponent()
        let coming = folder.appendingPathComponent(".DuoLoader-new.app"), going = folder.appendingPathComponent(".DuoLoader-old.app")
        for leftover in [coming, going] where files.fileExists(atPath: leftover.path) { try files.removeItem(at: leftover) }
        try files.copyItem(at: new, to: coming)
        defer { try? files.removeItem(at: coming) }
        try files.moveItem(at: old, to: going)
        do { try files.moveItem(at: coming, to: old) } catch { try files.moveItem(at: going, to: old); throw error }
        try? files.removeItem(at: going)
    }

    // MARK: Words

    /// What to say about DuoLoader's own version, wherever it's shown.
    public var words: (title: String, detail: String?) {
        let number = found?.number ?? myself.number
        switch stage {
        case .downloading(let part): return (part > 0 && part < 1 ? "Downloading \(number), \(Int(part * 100))%" : "Downloading \(number)…", nil)
        case .checking: return ("Checking \(number)…", nil)
        case .waiting: return ("DuoLoader \(number) is ready", "It opens as soon as nothing is being installed.")
        case .opening: return ("Opening DuoLoader \(number)…", nil)
        case .resting: break
        }
        if let problem { return problem.words(number) }
        if looking { return ("Looking for a newer version…", nil) }
        if let trouble = lookTrouble { let words = trouble.wordsWhileAdding(); return (words.title, words.detail) }
        if let unsigned { return ("DuoLoader \(unsigned) can’t be trusted", "It’s on GitHub, but not signed by DuoLoader’s maker. Don’t install it by hand either.") }
        if let offer { return ("DuoLoader \(offer.number) is available", offer.prerelease ? "A prerelease. You have \(myself.number)." : "You have \(myself.number).") }
        if let found { return ("You skipped DuoLoader \(found.number)", "You have \(myself.number).") }
        if cameFrom != nil { return ("DuoLoader is now \(myself.number)", nil) }
        return choice.lastLook == nil ? ("DuoLoader \(myself.number)", nil) : ("DuoLoader \(myself.number) is the newest version", nil)
    }
}

extension Updater.Problem {
    func words(_ number: String) -> (title: String, detail: String?) {
        switch self {
        case .github(let trouble): let words = trouble.wordsWhileAdding(); return (words.title, words.detail)
        case .damaged: return ("DuoLoader \(number) can’t be used", "What arrived isn’t the version that was signed. Nothing was changed.")
        case .needsNewerSystem(let system): return ("DuoLoader \(number) needs macOS \(system)", "Update macOS first, in System Settings, General.")
        case .notMovedYet: return ("Move DuoLoader to Applications first", "Quit it, drag it to the Applications folder and open it there. Then it can update itself.")
        case .notAllowed: return ("macOS didn’t let DuoLoader replace itself", "Allow DuoLoader in System Settings, Privacy & Security, App Management, and try again. Or drag the new one to Applications yourself.")
        }
    }
}
