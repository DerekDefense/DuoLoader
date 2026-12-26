import DuoLoaderCore
import Foundation

/// What went wrong, in words for the person who reads them.
public struct Trouble: Error, Equatable, Sendable {
    public var title: String, detail: String
    public init(_ title: String, _ detail: String) { (self.title, self.detail) = (title, detail) }
}

/// The key that releases are signed with. ssh-keygen makes it and uses it, which is part of macOS, and keeps it locked with a password.
/// The apps have the public half. The secret half never leaves this Mac, except as the copy that its owner saves.
public struct SigningKey: Sendable {
    public static let owner = "DerekDefense", use = "duo-release", shortest = 10
    let folder: URL
    let tools: Toolbox
    let finger: (any Finger)?
    public init(folder: URL, tools: Toolbox, finger: (any Finger)? = nil) { (self.folder, self.tools, self.finger) = (folder, tools, finger) }

    var secret: URL { folder.appendingPathComponent("key") }
    var half: URL { folder.appendingPathComponent("key.pub") }
    /// The password, if its owner wants to use a finger instead. It's locked too.
    private var locked: URL { folder.appendingPathComponent("password.locked") }

    /// One line, for the apps. It isn't secret.
    public var publicHalf: String? {
        guard FileManager.default.fileExists(atPath: secret.path), let text = try? String(contentsOf: half, encoding: .utf8) else { return nil }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    /// For a password manager. It's still locked with the password.
    public var secretHalf: String? { try? String(contentsOf: secret, encoding: .utf8) }

    public func make(password: String) async throws(Trouble) {
        guard publicHalf == nil else { throw Trouble("There is a key already", "It stays as it is.") }
        try await put { new in
            await run(["ssh-keygen", "-q", "-t", "ed25519", "-a", "100", "-C", "\(Self.owner) releases", "-f", new.path], password, makes: new)?.ok == true
                ? nil : Trouble("The key couldn’t be made", "Nothing was changed. Please try again.")
        } password: { password }
    }

    /// Puts back a copy that was saved, such as on another Mac.
    public func restore(_ text: String, password: String) async throws(Trouble) {
        guard publicHalf == nil else { throw Trouble("There is a key already", "It stays as it is.") }
        let lines = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard lines.first == "-----BEGIN OPENSSH PRIVATE KEY-----", lines.last == "-----END OPENSSH PRIVATE KEY-----" else {
            throw Trouble("That isn’t the secret half of a key", "In your password manager, copy everything from -----BEGIN to KEY-----, then try again.")
        }
        try await put { new in
            FileManager.default.createFile(atPath: new.path, contents: Data((lines.joined(separator: "\n") + "\n").utf8), attributes: [.posixPermissions: 0o600]) ? nil : Trouble("The key couldn’t be saved", "Nothing was changed.")
        } password: { password }
    }

    // MARK: A finger instead of the password

    var isFingerThere: Bool { finger?.isThere == true }
    var hasPassword: Bool { finger != nil && FileManager.default.fileExists(atPath: locked.path) }
    /// Only for a password that has just opened the key.
    func keep(_ password: String) throws {
        guard let finger else { return }
        let data = try finger.lock(password)
        forgetPassword()
        guard FileManager.default.createFile(atPath: locked.path, contents: data, attributes: [.posixPermissions: 0o600]) else { throw CocoaError(.fileWriteUnknown) }
    }
    func password(to reason: String) async -> Touch {
        guard let finger, let data = try? Data(contentsOf: locked) else { return .usePassword }
        let touch = await finger.open(data, to: reason)
        if touch == .lost { forgetPassword() }
        return touch
    }
    func forgetPassword() { try? FileManager.default.removeItem(at: locked) }

    /// Whatever goes wrong on the way, there is either a whole key afterwards or none.
    private func put(_ prepare: (URL) async -> Trouble?, password: () -> String) async throws(Trouble) {
        let files = FileManager.default, new = folder.appendingPathComponent("new-key"), itsHalf = new.appendingPathExtension("pub")
        defer { for file in [new, itsHalf] { try? files.removeItem(at: file) } }
        for file in [new, itsHalf] { try? files.removeItem(at: file) }
        try? files.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        if let trouble = await prepare(new) { throw trouble }
        // It's opened once, which shows that the password is right and gives the public half.
        let read = await run(["ssh-keygen", "-y", "-f", new.path], password()), words = read?.text.split(separator: " ") ?? []
        guard read?.ok == true, words.count >= 2, words[0] == "ssh-ed25519" else { throw Trouble("That isn’t the key’s password", "Nothing was changed.") }
        guard !(await tools.run(["ssh-keygen", "-y", "-P", "", "-f", new.path], limit: 30)).ok else { throw Trouble("This key has no password", "Nothing was changed.") }
        do {
            try Data("\(words[0]) \(words[1].trimmingCharacters(in: .whitespacesAndNewlines)) \(Self.owner) releases\n".utf8).write(to: half)
            try files.moveItem(at: new, to: secret)
            forgetPassword()     // of an earlier key
        } catch { try? files.removeItem(at: half); throw Trouble("The key couldn’t be saved", "Nothing was changed.") }
    }

    /// Leaves the signature beside the file, and makes sure that the apps will accept it.
    func sign(_ file: URL, password: String) async throws(Trouble) {
        guard publicHalf != nil else { throw Trouble("There is no key on this Mac", "Nothing was signed.") }
        let files = FileManager.default, signature = file.appendingPathExtension("sig")
        try? files.removeItem(at: signature)
        let made = await run(["ssh-keygen", "-q", "-Y", "sign", "-f", secret.path, "-n", Self.use, file.path], password)
        guard let made, made.ok else {
            throw made?.everything.contains("incorrect passphrase") != false ? Trouble("That isn’t the key’s password", "Nothing was signed. Please try again.") : Trouble("It couldn’t be signed", made?.lastLine ?? "")
        }
        guard await hasSigned(file) else {
            try? files.removeItem(at: signature)
            throw Trouble("The signature isn’t right", "Nothing was published.")
        }
    }

    /// Whether the signature beside the file is by this key, as the apps look at it.
    func hasSigned(_ file: URL) async -> Bool {
        guard let publicHalf else { return false }
        let allowed = file.deletingLastPathComponent().appendingPathComponent("allowed-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: allowed) }
        try? Data("\(Self.owner) \(publicHalf)\n".utf8).write(to: allowed)
        return await tools.run(["ssh-keygen", "-Y", "verify", "-f", allowed.path, "-I", Self.owner, "-n", Self.use, "-s", file.path + ".sig"], input: file, limit: 30).ok
    }

    /// ssh-keygen asks a small helper for the password. The helper reads it from a pipe that only this account can open, so it's never
    /// written to the disk, and never seen among the running programs.
    private func run(_ words: [String], _ password: String, makes new: URL? = nil) async -> ToolResult? {
        for _ in 1...5 {
            guard let said = await runOnce(words, password) else { return nil }
            // The helper can't be started while another program is just being started. ssh-keygen would go on without a password.
            guard said.everything.contains("ssh_askpass: exec") else { return said }
            for file in [new, new?.appendingPathExtension("pub")].compactMap(\.self) { try? FileManager.default.removeItem(at: file) }
        }
        return nil
    }
    private func runOnce(_ words: [String], _ password: String) async -> ToolResult? {
        let files = FileManager.default
        let folder = files.temporaryDirectory.appendingPathComponent("duosign-\(UUID().uuidString)"), pipe = folder.appendingPathComponent("password"), helper = folder.appendingPathComponent("ask")
        defer { try? files.removeItem(at: folder) }
        guard !password.isEmpty, password.utf8.count <= 500, !password.contains(where: \.isNewline),
              (try? files.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])) != nil, mkfifo(pipe.path, 0o600) == 0,
              files.createFile(atPath: helper.path, contents: Data("#!/bin/sh\nIFS= read -r word <\"$DUOSIGN_PASSWORD\" && printf '%s\\n' \"$word\"\n".utf8), attributes: [.posixPermissions: 0o700]) else { return nil }
        let end = open(pipe.path, O_RDWR | O_NONBLOCK)
        guard end >= 0 else { return nil }
        defer { close(end) }
        let lines = Array(String(repeating: password + "\n", count: 4).utf8)    // a new key asks twice
        guard write(end, lines, lines.count) == lines.count else { return nil }
        var tools = tools
        for (name, value) in ["SSH_ASKPASS": helper.path, "SSH_ASKPASS_REQUIRE": "force", "DISPLAY": ":0", "DUOSIGN_PASSWORD": pipe.path] { tools.environment[name] = value }
        return await tools.run(words, limit: 60)
    }
}

extension ToolResult {
    /// What a tool said last, which is usually the reason.
    var lastLine: String { everything.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.last { !$0.isEmpty } ?? "" }
}
