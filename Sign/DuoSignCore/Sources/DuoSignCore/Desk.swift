import DuoLoaderCore
import Foundation
import Observation

/// A release that GitHub has prepared and nobody else sees yet.
public struct Draft: Equatable, Hashable, Sendable {
    public var tag: String, changes: String, isPrerelease: Bool, made: Date?
    public var version: String { Self.version(tag) ?? tag }
    /// 1.2.0 for v1.2.0. Nothing if the tag isn't a version.
    static func version(_ tag: String) -> String? { tag.wholeMatch(of: /v?([0-9]+(?:\.[0-9]+)+(?:-[0-9A-Za-z.-]+)?)/).map { String($0.output.1) } }
}

/// What DuoSign knows: whether the key is there, who is signed in, and what waits to be signed.
@MainActor @Observable public final class Desk {
    public enum GitHub: Equatable, Sendable { case unknown, signedOut, fetchingTool, waiting(code: String?), ready(account: String) }
    public enum Signature: Equatable, Sendable { case none, mine, other }
    public struct Published: Equatable, Sendable { public var version: String, signature: Signature }
    public struct App: Identifiable, Equatable, Sendable {
        public var project: Project, waiting: [Draft] = [], published: Published? = nil
        /// GitHub answers for others, but not for this one.
        public var isMissing = false
        public var id: String { project.id }
        public var name: String { project.name }
        /// Whether it was added here, and can be taken away again.
        public var isAdded: Bool { !project.isOwn }
    }

    public private(set) var github = GitHub.unknown
    public private(set) var publicHalf: String?
    /// Whether a finger signs, instead of the password.
    public private(set) var takesFinger = false
    public private(set) var apps: [App]
    public private(set) var isLooking = false
    public private(set) var lastLook: Date?
    public private(set) var trouble: Trouble?

    private let hub: Hub
    private let key: SigningKey
    private let list: URL

    public init(folder: URL, tools: Toolbox = Toolbox(), finger: (any Finger)? = nil, pauses: [Double] = [2, 5, 10]) {
        hub = Hub(folder: folder, tools: tools, pauses: pauses)
        key = SigningKey(folder: folder, tools: tools, finger: finger)
        list = folder.appendingPathComponent("projects.json")
        let added = (try? JSONDecoder().decode([Project].self, from: Data(contentsOf: list))) ?? []
        apps = (Project.own + added.filter { !$0.isOwn }).map { App(project: $0) }
        publicHalf = key.publicHalf; takesFinger = key.hasPassword
    }

    // MARK: Projects

    public func find(_ text: String) async throws(Trouble) -> Found {
        guard case .ready(let account) = github else { throw Trouble("GitHub isn’t connected", "Connect to it first.") }
        guard let repository = Project.repository(in: text, account: account) else { throw Trouble("That isn’t a link to a project on GitHub", "It looks like https://github.com/name/project") }
        guard !apps.contains(where: { $0.id == repository.lowercased() }) else { throw Trouble("\(repository) is here already", "") }
        return try await hub.find(repository)
    }
    public func add(_ found: Found) async throws(Trouble) {
        guard !apps.contains(where: { $0.id == found.project.id }) else { return }
        apps.append(App(project: found.project))
        do { try save() } catch { apps.removeLast(); throw Trouble("\(found.project.name) couldn’t be added", "There may be no room left on this Mac.") }
        await look()
    }
    public func remove(_ app: App) {
        guard app.isAdded else { return }
        apps.removeAll { $0.id == app.id }; try? save()
    }
    private func save() throws { try JSONEncoder().encode(apps.filter(\.isAdded).map(\.project)).write(to: list, options: .atomic) }

    public func start() async {
        guard github == .unknown else { return }
        guard hub.hasTool else { github = .signedOut; return }
        guard await hub.hasRealTool() else { github = .signedOut; trouble = Hub.changed; return }
        do throws(Trouble) {
            if let account = try await hub.account() { github = .ready(account: account); await look() } else { github = .signedOut }
        } catch { github = .signedOut; trouble = error }
    }

    // MARK: The key

    public func makeKey(password: String) async throws(Trouble) { try await key.make(password: password); publicHalf = key.publicHalf }
    public func restoreKey(_ text: String, password: String) async throws(Trouble) { try await key.restore(text, password: password); publicHalf = key.publicHalf }
    public var secretHalf: String? { key.secretHalf }
    /// From now on, the password is typed again.
    public func forgetPassword() { key.forgetPassword(); takesFinger = key.hasPassword }

    // MARK: GitHub

    public func signIn() async {
        guard github == .signedOut || github == .unknown else { return }
        trouble = nil
        do throws(Trouble) {
            if await !hub.hasRealTool() { github = .fetchingTool; try await hub.fetchTool() }
            if let account = try await hub.account() { github = .ready(account: account) } else {
                github = .waiting(code: nil)
                try await hub.signIn { code in Task { @MainActor in if case .waiting = self.github { self.github = .waiting(code: code) } } }
                guard let account = try await hub.account() else { throw Trouble("You’re not signed in to GitHub", "Please try again.") }
                github = .ready(account: account)
            }
            await look()
        } catch { github = .signedOut; trouble = Task.isCancelled ? nil : error }
    }
    public func signOut() async {
        guard await hub.signOut() else { trouble = Trouble("You’re still signed in", "GitHub’s tool couldn’t sign out. Please try again. On GitHub’s page, you can also take the access back: Settings, Applications, GitHub CLI."); return }
        github = .signedOut; trouble = nil
        for i in apps.indices { apps[i].waiting = [] }
    }

    public func look() async {
        takesFinger = key.hasPassword
        guard !isLooking else { return }
        isLooking = true; defer { isLooking = false }
        // This Mac may have been offline when DuoSign was opened.
        if github == .signedOut, await hub.hasRealTool(), let account = try? await hub.account() { github = .ready(account: account) }
        guard case .ready = github else { return }
        guard hub.hasTool else { github = .signedOut; trouble = Hub.changed; return }
        var failed: [Trouble] = []
        for project in apps.map(\.project) {
            var new = App(project: project), failure: Trouble?
            do throws(Trouble) {
                let all = try await hub.releases(of: project)
                new.waiting = all.filter { $0.draft && Draft.version($0.tag_name) != nil }.map { Draft(tag: $0.tag_name, changes: Self.changes(in: $0.body ?? ""), isPrerelease: $0.prerelease, made: $0.created_at) }
                if let newest = all.first(where: { !$0.draft && !$0.prerelease && Draft.version($0.tag_name) != nil }), let version = Draft.version(newest.tag_name) {
                    new.published = Published(version: version, signature: newest.assets.contains { $0.name == "checksums.txt.sig" } ? try await signature(project, newest) : .none)
                }
            } catch { failure = error }
            guard let i = apps.firstIndex(where: { $0.id == project.id }) else { continue }     // it was removed in the meantime
            if let failure { failed.append(failure); apps[i].isMissing = true } else { apps[i] = new }
        }
        trouble = failed.count == apps.count ? failed.first : nil
        if failed.count < apps.count { lastLook = Date() } else { for i in apps.indices { apps[i].isMissing = false } }
    }

    /// Whose signature it is, looked at every time.
    private func signature(_ project: Project, _ release: Hub.Release) async throws(Trouble) -> Signature {
        let tag = release.tag_name
        let work = FileManager.default.temporaryDirectory.appendingPathComponent("duosign-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: work) }
        let got = await hub.run("release", "download", tag, "--repo", project.repository, "--pattern", "checksums.txt", "--pattern", "checksums.txt.sig", "--dir", work.path, "--clobber", limit: 60)
        guard got.ok else { throw Trouble("GitHub doesn’t answer", "Check that this Mac is online, then try again.") }
        let list = work.appendingPathComponent("checksums.txt"), text = (try? String(contentsOf: list, encoding: .utf8)) ?? ""
        // One that was signed for another release says nothing about this one, and the files have to be the ones on it.
        guard text.hasPrefix(project.heading(Draft.version(tag) ?? tag) + "\n"), var sums = Check.sums(in: text), await key.hasSigned(list) else { return .other }
        for name in ["checksums.txt", "checksums.txt.sig"] { sums[name] = await hub.sum(of: work.appendingPathComponent(name)) }
        return release.has(sums) ? .mine : .other
    }

    /// What the notes say before they come to how it's installed.
    static func changes(in notes: String) -> String {
        let lines = notes.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        return lines.prefix { !$0.hasPrefix("**") }.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public func check(_ draft: Draft, of app: App) -> Check { Check(project: app.project, draft: draft, hub: hub, key: key) }
}
