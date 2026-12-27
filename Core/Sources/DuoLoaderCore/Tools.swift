import Foundation

public struct ToolResult: Sendable {
    public var code: Int32
    public var out: Data
    public var err: Data
    public var text: String { String(decoding: out, as: UTF8.self) }
    public var everything: String { text + "\n" + String(decoding: err, as: UTF8.self) }
    public var ok: Bool { code == 0 }
    /// It was stopped, because it took too long.
    public var gaveUp: Bool { code == Self.late }
    static let late: Int32 = 124
}

/// Runs Apple's command line tools. They're found the way a shell finds them, in PATH, which for an app opened from the Finder means
/// macOS's own folders. A test can open DuoLoader with another PATH to put pretend devices in their place, and needs no special build.
public struct Toolbox: Sendable {
    public var environment: [String: String]
    public init(environment: [String: String] = ProcessInfo.processInfo.environment) {
        var environment = environment
        environment["LC_ALL"] = "en_US.UTF-8"           // the messages are read, so they have to be in one language
        if environment["PATH"] == nil { environment["PATH"] = "/usr/bin:/bin:/usr/sbin:/sbin" }
        self.environment = environment
    }

    /// Someone can have Xcode and still have the command line tools selected. Use Xcode all the same.
    public func findingXcode() async -> Toolbox {
        guard environment["DEVELOPER_DIR"] == nil else { return self }
        let chosen = await run("xcode-select", "-p")
        if chosen.ok, !chosen.text.contains("CommandLineTools") { return self }
        for app in ["/Applications/Xcode.app", "/Applications/Xcode-beta.app"] where FileManager.default.fileExists(atPath: app) {
            var other = self
            other.environment["DEVELOPER_DIR"] = app + "/Contents/Developer"
            return other
        }
        return self
    }

    @discardableResult public func run(_ words: String..., limit: Double = 120) async -> ToolResult { await run(words, limit: limit) }

    public func run(_ words: [String], input: URL? = nil, limit: Double = 120) async -> ToolResult {
        let environment = environment
        return await withCheckedContinuation { done in
            DispatchQueue.global(qos: .utility).async { done.resume(returning: Self.runNow(words, input, environment, limit)) }
        }
    }

    private static func runNow(_ words: [String], _ input: URL?, _ environment: [String: String], _ limit: Double) -> ToolResult {
        // Output goes to files, because a pipe that fills up would stop the tool.
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("duoloader-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let files = ["out", "err"].map { folder.appendingPathComponent($0) }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            for file in files { FileManager.default.createFile(atPath: file.path, contents: nil) }
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
            process.arguments = words
            process.environment = environment
            process.standardInput = try input.map { try FileHandle(forReadingFrom: $0) } ?? FileHandle.nullDevice
            process.standardOutput = try FileHandle(forWritingTo: files[0])
            process.standardError = try FileHandle(forWritingTo: files[1])
            let ended = DispatchSemaphore(value: 0)
            process.terminationHandler = { _ in ended.signal() }
            try process.run()
            var late = false
            if ended.wait(timeout: .now() + limit) == .timedOut {
                late = true
                process.terminate()
                // Someone waits for what is given up early, so it has less time to end by itself.
                if ended.wait(timeout: .now() + min(5, limit / 10)) == .timedOut { kill(process.processIdentifier, SIGKILL); ended.wait() }
            }
            var err = (try? Data(contentsOf: files[1])) ?? Data()
            if late { err += Data("\ngave up after \(Int(limit)) seconds".utf8) }
            return ToolResult(code: late ? ToolResult.late : process.terminationStatus, out: (try? Data(contentsOf: files[0])) ?? Data(), err: err)
        } catch {
            return ToolResult(code: 127, out: Data(), err: Data("couldn't start \(words.first ?? "")".utf8))
        }
    }
}

/// Lets one piece of work through at a time, in order.
@MainActor final class Turnstile {
    private var busy = false
    private var queue: [CheckedContinuation<Void, Never>] = []
    func through<T: Sendable>(_ work: @MainActor () async throws -> T) async rethrows -> T {
        if busy { await withCheckedContinuation { queue.append($0) } } else { busy = true }
        defer { if queue.isEmpty { busy = false } else { queue.removeFirst().resume() } }
        return try await work()
    }
}
