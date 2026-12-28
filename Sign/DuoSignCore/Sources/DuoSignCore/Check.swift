import DuoLoaderCore
import Foundation
import Observation

/// One release on its way from GitHub's draft to everyone: fetched, checked, signed, published. Nothing is signed that wasn't checked.
@MainActor @Observable public final class Check: Identifiable {
    public enum Step: Int, CaseIterable, Sendable { case fetch, list, proof }
    public enum Stage: Equatable, Sendable { case asking, checking(Step), checked, signing, published, refused(Step) }

    public let project: Project, draft: Draft
    public private(set) var stage = Stage.asking
    /// What it takes to sign. Nothing, if it's signed and only the rest has to be tried again.
    public enum Need: Equatable, Sendable { case password, finger, nothing }
    public private(set) var need = Need.password
    /// Whether a finger could do it the next time.
    public var canKeep: Bool { need == .password && isFingerThere && !key.hasPassword }
    /// Whether a finger could still do it, after it was cancelled or didn't work.
    public var canTouch: Bool { need == .password && isFingerThere && key.hasPassword }
    private var isFingerThere = false
    public private(set) var trouble: Trouble?
    /// The source it was built from, once its list of files says so.
    public private(set) var commit: String?
    /// The files that GitHub has given its proof for.
    public private(set) var proven: [String] = []

    private let hub: Hub
    private let key: SigningKey
    @ObservationIgnored private let work = FileManager.default.temporaryDirectory.appendingPathComponent("duosign-\(UUID().uuidString)")
    /// The checksums of everything that belongs to the release, as they were when it was checked.
    @ObservationIgnored private var sums: [String: String] = [:]
    @ObservationIgnored private var isClosed = false
    /// GitHub may need a moment until it shows what was just sent.
    @ObservationIgnored var pause = Duration.seconds(2)

    init(project: Project, draft: Draft, hub: Hub, key: SigningKey) { (self.project, self.draft, self.hub, self.key) = (project, draft, hub, key) }

    public var name: String { "\(project.name) \(draft.version)" }
    public var page: URL { URL(string: "https://github.com/\(repository)/releases/tag/\(tag)")! }
    public var source: URL? { commit.flatMap { URL(string: "https://github.com/\(repository)/commit/\($0)") } }
    private var repository: String { project.repository }
    private var tag: String { draft.tag }
    private var list: URL { work.appendingPathComponent("checksums.txt") }
    private var signature: URL { work.appendingPathComponent("checksums.txt.sig") }

    /// A code is the beginning of a commit's name: seven letters and digits, or more.
    public static func code(in text: String) -> String? {
        let code = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return code.wholeMatch(of: /[0-9a-f]{7,40}/) == nil ? nil : code
    }

    /// Checks the release against the code of the source that was meant to be released, which has to come from somewhere else than GitHub.
    public func start(code: String) async {
        guard let code = Self.code(in: code), stage == .asking else { return }
        trouble = nil
        guard await hub.hasRealTool() else { trouble = Hub.changed; return }
        defer { if isClosed { close() } }
        var step = Step.fetch
        do throws(Trouble) {
            stage = .checking(.fetch); try await fetch()
            guard !isClosed else { return }
            step = .list; stage = .checking(.list)
            let files = project.isOwn ? try await readList(code) : try await readFiles(code)
            step = .proof; stage = .checking(.proof); try await prove(files)
            if !project.isOwn { try await writeList(files) }
            sums["checksums.txt"] = await hub.sum(of: list)
            isFingerThere = key.isFingerThere
            need = isFingerThere && key.hasPassword ? .finger : .password
            stage = .checked
        } catch {
            trouble = error
            stage = step == .fetch ? .asking : .refused(step)
        }
    }

    private func fetch() async throws(Trouble) {
        try? FileManager.default.removeItem(at: work)
        try? FileManager.default.createDirectory(at: work, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let got = await hub.run("release", "download", tag, "--repo", repository, "--dir", work.path, "--clobber", limit: 1800)
        guard got.ok else { throw Trouble("\(name) couldn’t be fetched", got.reason) }
        try? FileManager.default.removeItem(at: signature)   // from an earlier try
    }

    /// A project that was added doesn't have to bring a list of its files. DuoSign writes it, once GitHub has proven every file.
    private func readFiles(_ code: String) async throws(Trouble) -> [String] {
        let files = ((try? FileManager.default.contentsOfDirectory(atPath: work.path)) ?? []).filter { $0 != "checksums.txt" }.sorted()
        guard !files.isEmpty else { throw Trouble("\(name) has no files", "There is nothing to sign.") }
        guard let found = await hub.commit(code, in: project) else { throw Trouble("The code doesn’t match", "\(project.name) has no source called \(code.prefix(7)), or this Mac isn’t online.") }
        commit = found
        return files
    }
    private func writeList(_ files: [String]) async throws(Trouble) {
        var text = "\(project.heading(draft.version))\n# made from \(commit ?? "")\n"
        for file in files {
            guard file.wholeMatch(of: /[^\s\/]+/) != nil, let sum = await hub.sum(of: work.appendingPathComponent(file)) else { throw Trouble("\(file) can’t be listed", "Its name has a space in it, or it couldn’t be read.") }
            text += "\(sum)  \(file)\n"; sums[file] = sum
        }
        do { try Data(text.utf8).write(to: list) } catch { throw Trouble("The list of files couldn’t be written", "There may be no room left on this Mac.") }
    }

    /// What the list says about each file. Nothing if there is anything on it that doesn't belong there.
    static func sums(in list: String) -> [String: String]? {
        var sums: [String: String] = [:]
        for line in list.components(separatedBy: "\n").dropFirst(2) where !line.isEmpty {
            guard let found = line.wholeMatch(of: /([0-9a-f]{64})  ([^\s\/]+)/), sums.updateValue(String(found.output.1), forKey: String(found.output.2)) == nil else { return nil }
        }
        return sums
    }

    private func readList(_ code: String) async throws(Trouble) -> [String] {
        let wrong = Trouble("This isn’t \(name)", "Its list of files is missing, or belongs to something else. Don’t publish it.")
        guard let text = try? String(contentsOf: list, encoding: .utf8) else { throw wrong }
        let lines = text.components(separatedBy: "\n")
        guard lines.count > 2, lines[0] == project.heading(draft.version), let source = lines[1].wholeMatch(of: /# made from ([0-9a-f]{40})/)?.output.1 else { throw wrong }
        commit = String(source)
        guard source.hasPrefix(code) else { throw Trouble("The code doesn’t match", "This was built from \(source.prefix(7)), and not from \(code.prefix(7)). Don’t publish it unless you know why.") }
        guard let listed = Self.sums(in: text) else { throw wrong }
        sums = listed
        let files = ((try? FileManager.default.contentsOfDirectory(atPath: work.path)) ?? []).filter { $0 != "checksums.txt" }.sorted()
        for file in files where sums[file] == nil { throw Trouble("\(file) isn’t on the list", "Someone added it after GitHub built the release. Don’t publish it.") }
        guard Set(files) == Set(sums.keys), !files.isEmpty else { throw Trouble("A file is missing", "Not everything on the list is there. Don’t publish it.") }
        for file in files where await hub.sum(of: work.appendingPathComponent(file)) != sums[file] { throw Trouble("\(file) isn’t the one on the list", "Someone changed it after GitHub built the release. Don’t publish it.") }
        return files + ["checksums.txt"]
    }

    private func prove(_ files: [String]) async throws(Trouble) {
        guard let commit else { return }
        var words = ["--repo", repository, "--source-digest", commit, "--deny-self-hosted-runners"]
        if project.isOwn { words += ["--signer-workflow", "\(repository)/.github/workflows/release.yml", "--source-ref", "refs/heads/main"] }
        for file in files {
            let said = await hub.run(["attestation", "verify", work.appendingPathComponent(file).path] + words, limit: 180)
            guard said.ok else { throw Trouble("GitHub has no proof for \(file)", "It doesn’t confirm that it built this file from this source. If this Mac is online, don’t publish it. \(said.lastLine)") }
            proven.append(file)
        }
    }

    /// Signs, and publishes what was checked and nothing else: right before it is published, and again right after, the files on GitHub have
    /// to be the same. If something went wrong on the way, trying again goes on from there and looks again too.
    /// If the password is to be kept, a finger does it the next time.
    public func sign(password: String = "", keep: Bool = false) async {
        guard stage == .checked else { return }
        trouble = nil; stage = .signing
        await publish(password: password)
        guard keep, need == .nothing else { return }
        do { try key.keep(password) } catch { if trouble == nil { trouble = Trouble("Touch ID couldn’t be turned on", "The next release asks for the password again. \(error.localizedDescription)") } }
    }

    /// Asks for a finger. The password is only asked for if that is cancelled or doesn't work.
    public func signWithFinger() async {
        guard stage == .checked, need == .finger || canTouch else { return }
        trouble = nil; stage = .signing
        switch await key.password(to: "sign and publish \(name)") {
        case .cancelled, .usePassword: need = .password; stage = .checked
        case .lost: need = .password; stage = .checked; trouble = Trouble("Touch ID can’t open the key any more", "That happens after a fingerprint was added to this Mac. Enter the password once more.")
        case .password(let password):
            await publish(password: password)
            // The key isn't the one that this password belongs to.
            if need != .nothing, stage == .checked { key.forgetPassword(); need = .password }
        }
    }

    private func publish(password: String) async {
        do throws(Trouble) {
            if need != .nothing { try await key.sign(list, password: password); sums["checksums.txt.sig"] = await hub.sum(of: signature); need = .nothing }
            // It may have worked the last time, and only the answer got lost.
            if try await onGitHub(tries: 1).isPublic { await lookOnceMore(); return }
            let files = project.isOwn ? [signature.path] : [list.path, signature.path]
            let sent = await hub.run(["release", "upload", tag] + files + ["--repo", repository, "--clobber"], limit: 180)
            guard sent.ok else { throw Trouble("The signature couldn’t be sent", "Nothing was published. Please try again. \(sent.reason)") }
            for pause in hub.pauses.map(Optional.some) + [nil] {
                let now = try await onGitHub()
                if now.isPublic { await lookOnceMore(); return }
                guard now.isAsChecked else {
                    trouble = Trouble("The files on GitHub aren’t the ones that were checked", "They were changed in the meantime. Nothing was published. If that wasn’t you, look at who can change this project."); stage = .refused(.list); return
                }
                let done = await hub.run(["release", "edit", tag, "--repo", repository, "--draft=false"] + (draft.isPrerelease ? [] : ["--latest"]), limit: 120, isTriedAgain: false)
                if done.ok { break }
                guard done.isHiccup, let pause else { throw Trouble("DuoSign can’t tell whether it’s published", "It’s signed, but GitHub didn’t confirm the rest. Please try again. \(done.reason)") }
                try? await Task.sleep(for: .seconds(pause))
            }
        } catch { trouble = error; stage = .checked; return }
        await lookOnceMore()
    }

    /// Once the release is public. If it isn't what was checked, it's hidden again.
    private func lookOnceMore() async {
        do throws(Trouble) {
            if try await onGitHub().isAsChecked { stage = .published; return }
            let isHidden = await hub.run("release", "edit", tag, "--repo", repository, "--draft=true").ok
            trouble = Trouble("Someone changed \(name) after it was published", isHidden ? "DuoSign has hidden it again. The apps wouldn’t have installed it. Look at who can change this project." : "It’s still public. Delete it on GitHub now. The apps don’t install it, but people could, by hand.")
            stage = .refused(.list)
        } catch { trouble = Trouble("It’s published, but GitHub didn’t answer afterwards", "So DuoSign couldn’t compare the files once more. It does that whenever it looks for releases."); stage = .published }
    }

    /// The release as it is on GitHub now: whether anyone can see it, and whether it has exactly the files that were checked. There may be only one of this number.
    private func onGitHub(tries: Int = 4) async throws(Trouble) -> (isPublic: Bool, isAsChecked: Bool) {
        var now = (isPublic: false, isAsChecked: false)
        for i in 1...tries {
            let found = try await hub.releases(of: project).filter { $0.tag_name == tag }
            now = (found.contains { !$0.draft }, found.count == 1 && found[0].has(sums))
            if now.isAsChecked { break }
            if i < tries { try? await Task.sleep(for: pause) }
        }
        return now
    }

    public func close() { isClosed = true; try? FileManager.default.removeItem(at: work) }
}
