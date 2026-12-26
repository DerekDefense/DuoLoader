import Foundation

/// A repository whose releases are signed here.
public struct Project: Codable, Hashable, Sendable, Identifiable {
    /// Its owner and its name, such as DerekDefense/DuoLoader.
    public var repository: String
    public var id: String { repository.lowercased() }
    public var name: String { String(repository.split(separator: "/").last ?? "") }
    /// How the list of a release's files begins. It has the owner too, so that the signature for one project never counts for another of the same name.
    func heading(_ version: String) -> String { "# \(repository) \(version)" }

    /// They are always there. Their releases bring a list of their files, and are built on the main branch by release.yml.
    static let own = ["DuoLoader", "DuoShine", "DuoLight"].map { Project(repository: "\(SigningKey.owner)/\($0)") }
    var isOwn: Bool { Self.own.contains { $0.id == id } }

    /// Reads a link, owner/name, or just the name of one of the account's own repositories.
    static func repository(in text: String, account: String) -> String? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let found = text.wholeMatch(of: /(?:https?:\/\/)?(?:www\.)?github\.com\/([A-Za-z0-9-]+)\/([A-Za-z0-9._-]+)(?:[\/?#].*)?/)?.output ?? text.wholeMatch(of: /([A-Za-z0-9-]+)\/([A-Za-z0-9._-]+)/)?.output
        let owner = found.map { String($0.1) } ?? account
        var name = found.map { String($0.2) } ?? text
        if name.hasSuffix(".git") { name.removeLast(4) }
        return name.wholeMatch(of: /[A-Za-z0-9._-]*[A-Za-z0-9_-][A-Za-z0-9._-]*/) == nil ? nil : "\(owner)/\(name)"
    }
}

/// What DuoSign finds out about a repository by itself.
public struct Found: Equatable, Sendable {
    public var project: Project
    /// A workflow has GitHub prove where the files were built.
    public var provesFiles: Bool
    /// A workflow leaves its releases as drafts, so that they wait to be signed.
    public var waitsAsDraft: Bool
    public var isReady: Bool { provesFiles && waitsAsDraft }

    init(_ repository: String, workflows: [String]) {
        let lines = workflows.flatMap { $0.split(whereSeparator: \.isNewline) }.filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("#") }
        project = Project(repository: repository)
        provesFiles = lines.contains { $0.contains(/\buses:\s*["']?actions\/attest(?:-build-provenance)?@/) }
        waitsAsDraft = lines.contains { $0.contains(/--draft(?![\w=-])|--draft=true\b|\bdraft:\s*["']?true\b/) }
    }

    /// For whoever builds the project: what DuoSign and the apps need from it.
    public func instructions(publicHalf: String) -> String {
        var points: [String] = []
        if !provesFiles { points.append("- The release workflow has GitHub attest every file of the release: actions/attest-build-provenance, with the permissions id-token: write and attestations: write.") }
        if !waitsAsDraft { points.append("- It leaves the release as a draft, with a tag such as v1.2.0. DuoSign publishes it.") }
        points.append("""
            - If \(project.name) updates itself, it installs a new version only if the release’s checksums.txt is signed in checksums.txt.sig, begins with the line “\(project.heading("1.2.0"))” with the version that was offered, and has the file’s SHA-256. DuoSign writes both files. The signature is checked as ssh-keygen -Y verify does it, with the identity \(SigningKey.owner), the namespace \(SigningKey.use) and this public key:

            \(publicHalf)
            """)
        return "Please prepare https://github.com/\(project.repository) so that its releases can be signed with DuoSign:\n\n" + points.joined(separator: "\n") + "\n\nDuoLoader does the same, as an example: https://github.com/\(SigningKey.owner)/DuoLoader/blob/main/docs/development.md\n"
    }
}
