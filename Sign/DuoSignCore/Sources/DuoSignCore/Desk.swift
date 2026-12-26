import DuoLoaderCore
import Foundation
import Observation

/// A release that GitHub has prepared and nobody else sees yet.
public struct Draft: Equatable, Hashable, Sendable {
    public var version: String, changes: String, isPrerelease: Bool, made: Date?
}

/// What DuoSign knows: whether the key is there, who is signed in, and what waits to be signed.
@MainActor @Observable public final class Desk {
    public enum GitHub: Equatable, Sendable { case unknown, signedOut, fetchingTool, waiting(code: String?), ready(account: String) }
    public enum Signature: Equatable, Sendable { case none, mine, other }
    public struct Published: Equatable, Sendable { public var version: String, signature: Signature }
    public struct App: Identifiable, Equatable, Sendable {
        public var name: String, waiting: [Draft] = [], published: Published? = nil
        public var id: String { name }
    }

    public private(set) var github = GitHub.unknown
    public private(set) var publicHalf: String?
    public private(set) var apps = ["DuoLoader", "DuoShine", "DuoLight"].map { App(name: $0) }
    public private(set) var isLooking = false
    public private(set) var lastLook: Date?
    public private(set) var trouble: Trouble?

    private let hub: Hub
    private let key: SigningKey

    public init(folder: URL, tools: Toolbox = Toolbox()) {
        hub = Hub(folder: folder, tools: tools)
        key = SigningKey(folder: folder, tools: tools)
        publicHalf = key.publicHalf
    }

    public func start() async {
        guard github == .unknown else { return }
        guard hub.hasTool else { github = .signedOut; return }
        do throws(Trouble) {
            if let account = try await hub.account() { github = .ready(account: account); await look() } else { github = .signedOut }
        } catch { github = .signedOut; trouble = error }
    }

    // MARK: The key

    public func makeKey(password: String) async throws(Trouble) { try await key.make(password: password); publicHalf = key.publicHalf }
    public func restoreKey(_ text: String, password: String) async throws(Trouble) { try await key.restore(text, password: password); publicHalf = key.publicHalf }
    public var secretHalf: String? { key.secretHalf }

    // MARK: GitHub

    public func signIn() async {
        guard github == .signedOut || github == .unknown else { return }
        trouble = nil
        do throws(Trouble) {
            if !hub.hasTool { github = .fetchingTool; try await hub.fetchTool() }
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
        await hub.signOut()
        github = .signedOut
        for i in apps.indices { apps[i].waiting = [] }
    }

    public func look() async {
        guard !isLooking else { return }
        isLooking = true; defer { isLooking = false }
        // This Mac may have been offline when DuoSign was opened.
        if github == .signedOut, hub.hasTool, let account = try? await hub.account() { github = .ready(account: account) }
        guard case .ready = github else { return }
        do throws(Trouble) {
            for i in apps.indices {
                let all = try await hub.releases(of: apps[i].name)
                func number(_ release: Hub.Release) -> String? { release.tag_name.wholeMatch(of: /v([0-9]+\.[0-9]+\.[0-9]+)/).map { String($0.output.1) } }
                apps[i].waiting = all.filter(\.draft).compactMap { release in
                    number(release).map { Draft(version: $0, changes: Self.changes(in: release.body ?? ""), isPrerelease: release.prerelease, made: release.created_at) }
                }
                if let newest = all.first(where: { !$0.draft && !$0.prerelease && number($0) != nil }) {
                    apps[i].published = Published(version: number(newest)!, signature: newest.assets.contains { $0.name == "checksums.txt.sig" } ? try await signature(apps[i].name, newest.tag_name) : .none)
                } else { apps[i].published = nil }
            }
            lastLook = Date(); trouble = nil
        } catch { trouble = error }
    }

    /// Whose signature it is, looked at every time.
    private func signature(_ app: String, _ tag: String) async throws(Trouble) -> Signature {
        let work = FileManager.default.temporaryDirectory.appendingPathComponent("duosign-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: work) }
        let got = await hub.run("release", "download", tag, "--repo", "\(SigningKey.owner)/\(app)", "--pattern", "checksums.txt", "--pattern", "checksums.txt.sig", "--dir", work.path, limit: 60)
        guard got.ok else { throw Trouble("GitHub doesn’t answer", "Check that this Mac is online, then try again.") }
        return await key.hasSigned(work.appendingPathComponent("checksums.txt")) ? .mine : .other
    }

    /// What the notes say before they come to how it's installed.
    static func changes(in notes: String) -> String {
        let lines = notes.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        return lines.prefix { !$0.hasPrefix("**") }.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public func check(_ draft: Draft, of app: App) -> Check { Check(app: app.name, draft: draft, hub: hub, key: key) }
}
