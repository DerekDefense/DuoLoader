import Foundation

/// The list of a release's files and their checksums, signed with a key that isn't on GitHub (Sign/DuoSignCore). DuoLoader updates itself only
/// with what is on such a list. So someone who gets into the GitHub account can publish something there, but nothing that is installed.
struct SignedList: Sendable {
    /// The checksums by file name.
    var sums: [String: String]
    static let owner = "DerekDefense", use = "duo-release"

    /// Nothing if there is no list, if it isn't signed with this key, or if it belongs to another app or version.
    static func fetch(_ app: String, _ tag: String, key: String, github: GitHub, tools: Toolbox) async throws -> SignedList? {
        guard !key.isEmpty, let list = try await github.small("\(owner)/\(app)/releases/download/\(tag)/checksums.txt"),
              let signature = try await github.small("\(owner)/\(app)/releases/download/\(tag)/checksums.txt.sig") else { return nil }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("duoloader-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let files = ["list", "signature", "allowed"].map { folder.appendingPathComponent($0) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        // One key to a line. During a change from one key to another there are two.
        let allowed = key.split(whereSeparator: \.isNewline).map { "\(owner) \($0.trimmingCharacters(in: .whitespaces))\n" }.joined()
        for (data, file) in zip([list, signature, Data(allowed.utf8)], files) { try data.write(to: file) }
        guard await tools.run(["ssh-keygen", "-Y", "verify", "-f", files[2].path, "-I", owner, "-n", use, "-s", files[1].path], input: files[0], limit: 30).ok else { return nil }
        return SignedList(String(decoding: list, as: UTF8.self), of: app, tag)
    }

    init?(_ text: String, of app: String, _ tag: String) {
        let lines = text.components(separatedBy: "\n")
        guard tag.hasPrefix("v"), lines.first == "# \(Self.owner)/\(app) \(tag.dropFirst())" else { return nil }
        sums = [:]
        for line in lines where !line.hasPrefix("#") && !line.isEmpty {
            let parts = line.components(separatedBy: "  ")
            guard parts.count == 2, parts[0].range(of: "^[0-9a-f]{64}$", options: .regularExpression) != nil, sums.updateValue(parts[0], forKey: parts[1]) == nil else { return nil }
        }
    }

    // MARK: DuoLight, which has the same maker

    /// What came out before releases were signed, by its checksum.
    private static let older: Set<String> = [
        "495f3ebd93ce1d1e17867e2fd24bbff35242c641b54e6d0a639d6606fa12c497", "c7bda0588d98cabd70cfe3559b1e81b8111634baec897fe585c65d8721f94c3b",
        "2ce3d14daa75f51833e458caa4cf4ea19859424ea598029d5f8de7f6fca17e7f", "2a84a387b42f5e7574ea39e9398e8d37f35d68792cf402866d9638e59ba08554",
    ]
    /// Whether a downloaded build is what it says. Of other people's apps DuoLoader can't know, so those are let through.
    static func vouches(for build: Build, sum: String, key: String, github: GitHub, tools: Toolbox) async throws -> Bool {
        guard let parts = build.download?.pathComponents, parts.count > 2, parts[1].lowercased() == owner.lowercased(), parts[2].lowercased() == "duolight" else { return true }
        if older.contains(sum) { return true }
        guard let tag = build.tag else { return false }
        return try await fetch("DuoLight", tag, key: key, github: github, tools: tools)?.sums[build.file] == sum
    }
}
