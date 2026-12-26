import DuoLoaderCore
import Foundation

/// GitHub, through its own command line tool, because that can check GitHub's proof of how a file was built.
/// DuoSign fetches the tool by itself, keeps it in its own folder, and takes it only if Apple vouches that GitHub made it.
public struct Hub: Sendable {
    static let maker = #"=anchor apple generic and certificate 1[field.1.2.840.113635.100.6.2.6] exists and certificate leaf[subject.OU] = "VEKTX9H2N7""#
    let folder: URL
    let tools: Toolbox
    /// How many seconds to wait before the next try, when the connection fails.
    let pauses: [Double]
    public init(folder: URL, tools: Toolbox, pauses: [Double]) {
        self.folder = folder; self.pauses = pauses
        var tools = tools
        for name in ["GH_TOKEN", "GITHUB_TOKEN", "GH_HOST", "GH_REPO"] { tools.environment[name] = nil }
        for (name, value) in ["GH_CONFIG_DIR": folder.appendingPathComponent("github").path, "GH_PROMPT_DISABLED": "1", "GH_NO_UPDATE_NOTIFIER": "1", "NO_COLOR": "1"] { tools.environment[name] = value }
        self.tools = tools
    }

    var tool: URL { folder.appendingPathComponent("gh") }
    var hasTool: Bool { FileManager.default.isExecutableFile(atPath: tool.path) }
    /// Whether the tool is there and still the one that GitHub made. This is looked at when DuoSign opens, and again before every release.
    /// One that was changed is thrown away, and the next connection fetches a new one.
    func hasRealTool() async -> Bool {
        guard hasTool else { return false }
        if await tools.run("codesign", "--verify", "--strict", "-R", Self.maker, tool.path).ok { return true }
        try? FileManager.default.removeItem(at: tool)
        return false
    }
    static let changed = Trouble("GitHub’s tool was changed", "Something on this Mac replaced it, so DuoSign threw it away. Connect to GitHub again to fetch a new one.")

    func run(_ words: String..., limit: Double = 120) async -> ToolResult { await run(words, limit: limit) }
    /// If the connection fails for a moment, it's tried again, except for what needs a look first.
    func run(_ words: [String], limit: Double, isTriedAgain: Bool = true) async -> ToolResult {
        var said = await tools.run([tool.path] + words, limit: limit)
        for seconds in isTriedAgain ? pauses : [] where !said.ok && said.isHiccup && !Task.isCancelled {
            try? await Task.sleep(for: .seconds(seconds))
            said = await tools.run([tool.path] + words, limit: limit)
        }
        return said
    }

    func sum(of file: URL) async -> String? {
        let said = await tools.run(["shasum", "-a", "256", file.path], limit: 300)
        return said.ok ? said.text.split(separator: " ").first.map(String.init) : nil
    }

    func fetchTool() async throws(Trouble) {
        let files = FileManager.default, work = files.temporaryDirectory.appendingPathComponent("duosign-\(UUID().uuidString)"), zip = work.appendingPathComponent("gh.zip")
        defer { try? files.removeItem(at: work) }
        let offline = Trouble("GitHub’s tool couldn’t be fetched", "Check that this Mac is online, then try again.")
        for place in [work, folder] { try? files.createDirectory(at: place, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]) }
        let newest = await tools.run(["curl", "-fsS", "--proto", "=https", "-m", "30", "-o", "/dev/null", "-w", "%{redirect_url}", "https://github.com/cli/cli/releases/latest"], limit: 40)
        guard newest.ok, let tag = newest.text.components(separatedBy: "/tag/v").last, tag.wholeMatch(of: /[0-9]+\.[0-9]+\.[0-9]+/) != nil else { throw offline }
        #if arch(arm64)
        let kind = "arm64"
        #else
        let kind = "amd64"
        #endif
        guard await tools.run(["curl", "-fsSL", "--proto", "=https", "--proto-redir", "=https", "-m", "600", "-o", zip.path, "https://github.com/cli/cli/releases/download/v\(tag)/gh_\(tag)_macOS_\(kind).zip"], limit: 620).ok,
              await tools.run("ditto", "-x", "-k", zip.path, work.path).ok else { throw offline }
        let new = work.appendingPathComponent("gh_\(tag)_macOS_\(kind)/bin/gh")
        guard await tools.run("codesign", "--verify", "--strict", "-R", Self.maker, new.path).ok else {
            throw Trouble("This isn’t GitHub’s tool", "Apple doesn’t confirm that GitHub made it, so it was thrown away.")
        }
        try? files.removeItem(at: tool)
        do { try files.moveItem(at: new, to: tool) } catch { throw Trouble("GitHub’s tool couldn’t be saved", "There may be no room left on this Mac.") }
    }

    /// The name of the account, or nothing if nobody is signed in.
    func account() async throws(Trouble) -> String? {
        guard await run("auth", "status", "--hostname", "github.com", limit: 30).ok else { return nil }
        let name = await run("api", "user", "--jq", ".login", limit: 30)
        guard name.ok else { throw Trouble("GitHub doesn’t answer", "Check that this Mac is online, then try again.") }
        return name.text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// GitHub gives a short code to enter on its page. This ends once that is done.
    func signIn(showing code: @escaping @Sendable (String) -> Void) async throws(Trouble) {
        let words = [tool.path, "auth", "login", "--hostname", "github.com", "--git-protocol", "https", "--web"], environment = tools.environment
        let work = FileManager.default.temporaryDirectory.appendingPathComponent("duosign-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: work) }
        let process = Process(), ended = Ended(), said = work.appendingPathComponent("said"), failed = Trouble("You’re not signed in to GitHub", "The code wasn’t entered in time, or GitHub refused. Please try again.")
        do {
            try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            _ = FileManager.default.createFile(atPath: said.path, contents: nil)
            let file = try FileHandle(forWritingTo: said)
            process.executableURL = URL(fileURLWithPath: words[0]); process.arguments = Array(words.dropFirst()); process.environment = environment
            process.standardInput = FileHandle.nullDevice; process.standardOutput = file; process.standardError = file
            process.terminationHandler = { _ in ended.isSo = true }
            try process.run()
        } catch { throw failed }
        var isShown = false, isStopped = false
        while !ended.isSo {
            if Task.isCancelled, !isStopped { isStopped = true; kill(process.processIdentifier, SIGKILL) }
            if !isShown, let text = try? String(contentsOf: said, encoding: .utf8), let found = text.firstMatch(of: /\b[A-Z0-9]{4}-[A-Z0-9]{4}\b/) { isShown = true; code(String(found.output)) }
            await Task.detached { try? await Task.sleep(for: .milliseconds(100)) }.value     // a pause that being cancelled doesn't cut short
        }
        guard process.terminationStatus == 0, process.terminationReason == .exit else { throw failed }
    }

    private final class Ended: @unchecked Sendable {
        private let lock = NSLock()
        private var value = false
        var isSo: Bool { get { lock.withLock { value } } set { lock.withLock { value = newValue } } }
    }

    /// Whether nobody is signed in any more, which the tool is asked once it has signed out.
    func signOut() async -> Bool {
        _ = await run("auth", "logout", "--hostname", "github.com", limit: 30)
        return await run("auth", "status", "--hostname", "github.com", limit: 30).everything.contains("not logged into any")
    }

    struct Release: Decodable, Sendable {
        /// GitHub works out the digest by itself when a file arrives.
        struct Asset: Decodable, Sendable { var name: String, size: Int, digest: String? }
        var tag_name: String, body: String?, draft: Bool, prerelease: Bool, created_at: Date?, published_at: Date?, assets: [Asset]
        /// Whether it has exactly these files, given by name and checksum.
        func has(_ sums: [String: String]) -> Bool { assets.count == sums.count && assets.allSatisfy { file in sums[file.name].map { "sha256:" + $0 == file.digest } ?? false } }
    }
    func releases(of project: Project) async throws(Trouble) -> [Release] {
        let answer = await run("api", "repos/\(project.repository)/releases?per_page=30", limit: 60)
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        guard answer.ok, let list = try? decoder.decode([Release].self, from: answer.out) else { throw Trouble("GitHub doesn’t answer", "Check that this Mac is online, then try again.") }
        return list
    }

    /// The whole name of the commit that begins like this.
    func commit(_ code: String, in project: Project) async -> String? {
        let answer = await run("api", "repos/\(project.repository)/commits/\(code)", "--jq", ".sha", limit: 60), name = answer.text.trimmingCharacters(in: .whitespacesAndNewlines)
        return answer.ok && name.hasPrefix(code) && name.wholeMatch(of: /[0-9a-f]{40}/) != nil ? name : nil
    }

    /// Looks at a repository, and at how it builds its releases.
    func find(_ repository: String) async throws(Trouble) -> Found {
        struct Answer: Decodable { struct Rights: Decodable { var push: Bool }; var full_name: String, permissions: Rights?, archived: Bool? }
        struct File: Decodable { var path: String, type: String }
        let offline = Trouble("GitHub doesn’t answer", "Check that this Mac is online, then try again.")
        let answer = await run("api", "repos/\(repository)", limit: 60)
        guard answer.ok else { throw answer.everything.contains("404") ? Trouble("There is no \(repository) on GitHub", "Check the link. If it’s private, your account has to be allowed to see it.") : offline }
        guard let it = try? JSONDecoder().decode(Answer.self, from: answer.out) else { throw offline }
        guard it.permissions?.push == true, it.archived != true else { throw Trouble("You can’t publish for \(it.full_name)", it.archived == true ? "It’s archived on GitHub." : "Your account on GitHub isn’t allowed to.") }
        let list = await run("api", "repos/\(it.full_name)/contents/.github/workflows", limit: 60)
        guard list.ok || list.everything.contains("404") else { throw offline }
        var workflows: [String] = []
        for file in (try? JSONDecoder().decode([File].self, from: list.out)) ?? [] where file.type == "file" && (file.path.hasSuffix(".yml") || file.path.hasSuffix(".yaml")) {
            let text = await run("api", "repos/\(it.full_name)/contents/\(file.path)", "-H", "Accept: application/vnd.github.raw", limit: 60)
            guard text.ok else { throw offline }
            workflows.append(text.text)
        }
        return Found(it.full_name, workflows: workflows)
    }
}

extension ToolResult {
    /// Whether the connection was the trouble, or GitHub was too busy, and not what it was asked for.
    var isHiccup: Bool {
        ["timeout", "timed out", "connection re", "connection was", "no such host", "network is", "unexpected EOF", "error connecting to", "HTTP 500", "HTTP 502", "HTTP 503", "HTTP 504"].contains { everything.localizedCaseInsensitiveContains($0) }
    }
    /// Why it went wrong, for the person who reads it.
    var reason: String { isHiccup ? "The connection to GitHub keeps failing. Your key and the release are fine." : lastLine }
}
