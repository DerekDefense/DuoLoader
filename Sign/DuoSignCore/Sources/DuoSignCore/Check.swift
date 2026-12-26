import DuoLoaderCore
import Foundation
import Observation

/// One release on its way from GitHub's draft to everyone: fetched, checked, signed, published. Nothing is signed that wasn't checked.
@MainActor @Observable public final class Check: Identifiable {
    public enum Step: Int, CaseIterable, Sendable { case fetch, list, proof }
    public enum Stage: Equatable, Sendable { case asking, checking(Step), checked, signing, published, refused(Step) }

    public let app: String, draft: Draft
    public private(set) var stage = Stage.asking
    public private(set) var trouble: Trouble?
    /// The source it was built from, once its list of files says so.
    public private(set) var commit: String?
    /// The files that GitHub has given its proof for.
    public private(set) var proven: [String] = []

    private let hub: Hub
    private let key: SigningKey
    @ObservationIgnored private let work = FileManager.default.temporaryDirectory.appendingPathComponent("duosign-\(UUID().uuidString)")
    @ObservationIgnored private var isWithNewSignature = false
    @ObservationIgnored private var isClosed = false

    init(app: String, draft: Draft, hub: Hub, key: SigningKey) { (self.app, self.draft, self.hub, self.key) = (app, draft, hub, key) }

    public var name: String { "\(app) \(draft.version)" }
    public var page: URL { URL(string: "https://github.com/\(repository)/releases/tag/\(tag)")! }
    public var source: URL? { commit.flatMap { URL(string: "https://github.com/\(repository)/commit/\($0)") } }
    private var repository: String { "\(SigningKey.owner)/\(app)" }
    private var tag: String { "v" + draft.version }

    /// A code is the beginning of a commit's name: seven letters and digits, or more.
    public static func code(in text: String) -> String? {
        let code = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return code.wholeMatch(of: /[0-9a-f]{7,40}/) == nil ? nil : code
    }

    /// Checks the release against the code of the source that was meant to be released, which has to come from somewhere else than GitHub.
    public func start(code: String) async {
        guard let code = Self.code(in: code), stage == .asking else { return }
        trouble = nil
        defer { if isClosed { close() } }
        var step = Step.fetch
        do throws(Trouble) {
            stage = .checking(.fetch); try await fetch()
            guard !isClosed else { return }
            step = .list; stage = .checking(.list); let files = try await readList(code)
            step = .proof; stage = .checking(.proof); try await prove(files)
            stage = .checked
        } catch {
            trouble = error
            stage = step == .fetch ? .asking : .refused(step)
        }
    }

    private func fetch() async throws(Trouble) {
        try? FileManager.default.removeItem(at: work)
        try? FileManager.default.createDirectory(at: work, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let got = await hub.run("release", "download", tag, "--repo", repository, "--dir", work.path, limit: 1800)
        guard got.ok else { throw Trouble("\(name) couldn’t be fetched", got.lastLine) }
        try? FileManager.default.removeItem(at: work.appendingPathComponent("checksums.txt.sig"))   // from an earlier try
    }

    private func readList(_ code: String) async throws(Trouble) -> [String] {
        let wrong = Trouble("This isn’t \(name)", "Its list of files is missing, or belongs to something else. Don’t publish it.")
        guard let text = try? String(contentsOf: work.appendingPathComponent("checksums.txt"), encoding: .utf8) else { throw wrong }
        let lines = text.components(separatedBy: "\n")
        guard lines.count > 2, lines[0] == "# \(name)", let source = lines[1].wholeMatch(of: /# made from ([0-9a-f]{40})/)?.output.1 else { throw wrong }
        commit = String(source)
        guard source.hasPrefix(code) else { throw Trouble("The code doesn’t match", "This was built from \(source.prefix(7)), and not from \(code.prefix(7)). Don’t publish it unless you know why.") }
        var sums: [String: String] = [:]
        for line in lines.dropFirst(2) where !line.isEmpty {
            guard let found = line.wholeMatch(of: /([0-9a-f]{64})  ([^\s\/]+)/), sums.updateValue(String(found.output.1), forKey: String(found.output.2)) == nil else { throw wrong }
        }
        let files = ((try? FileManager.default.contentsOfDirectory(atPath: work.path)) ?? []).filter { $0 != "checksums.txt" }.sorted()
        for file in files where sums[file] == nil { throw Trouble("\(file) isn’t on the list", "Someone added it after GitHub built the release. Don’t publish it.") }
        guard Set(files) == Set(sums.keys), !files.isEmpty else { throw Trouble("A file is missing", "Not everything on the list is there. Don’t publish it.") }
        for file in files where await hub.sum(of: work.appendingPathComponent(file)) != sums[file] { throw Trouble("\(file) isn’t the one on the list", "Someone changed it after GitHub built the release. Don’t publish it.") }
        return files + ["checksums.txt"]
    }

    private func prove(_ files: [String]) async throws(Trouble) {
        guard let commit else { return }
        for file in files {
            let said = await hub.run("attestation", "verify", work.appendingPathComponent(file).path, "--repo", repository, "--signer-workflow", "\(repository)/.github/workflows/release.yml",
                                     "--source-ref", "refs/heads/main", "--source-digest", commit, "--deny-self-hosted-runners", limit: 180)
            guard said.ok else { throw Trouble("GitHub has no proof for \(file)", "It doesn’t confirm that it built this file from this source. If this Mac is online, don’t publish it. \(said.lastLine)") }
            proven.append(file)
        }
    }

    /// If it was signed but couldn't be published, trying again goes on from there.
    public func sign(password: String) async {
        guard stage == .checked else { return }
        trouble = nil; stage = .signing
        do throws(Trouble) {
            let list = work.appendingPathComponent("checksums.txt")
            if !isWithNewSignature { try await key.sign(list, password: password); isWithNewSignature = true }
            let sent = await hub.run("release", "upload", tag, list.path + ".sig", "--repo", repository, "--clobber", limit: 180)
            guard sent.ok else { throw Trouble("The signature couldn’t be sent", "Nothing was published. Please try again. \(sent.lastLine)") }
            let done = draft.isPrerelease ? await hub.run("release", "edit", tag, "--repo", repository, "--draft=false") : await hub.run("release", "edit", tag, "--repo", repository, "--draft=false", "--latest")
            guard done.ok else { throw Trouble("It’s signed, but couldn’t be published", "Please try again. \(done.lastLine)") }
            stage = .published
        } catch { trouble = error; stage = .checked }
    }

    public func close() { isClosed = true; try? FileManager.default.removeItem(at: work) }
}
