import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Where bytes come from. The real one is `GitHubOnly`; checks use a pretend one.
public protocol Transport: Sendable {
    func get(_ url: URL) async throws -> (Data, HTTPURLResponse)
    func download(_ url: URL, to file: URL, progress: @escaping @Sendable (Double) -> Void) async throws
}

public struct Release: Hashable, Sendable, Identifiable {
    public var id: String { tag }
    public var tag: String
    public var title: String
    public var date: Date
    public var prerelease: Bool
    public var notes: String?
    public var files: [Build]
}

public struct GitHub: Sendable {
    let transport: Transport
    public init(transport: Transport) { self.transport = transport }

    /// Understands what people paste: a link to any page of the repository, owner/name, or a clone address.
    public static func repository(in text: String) -> (owner: String, name: String)? {
        var text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        for start in ["https://", "http://", "ssh://", "git@", "www."] where text.lowercased().hasPrefix(start) { text = String(text.dropFirst(start.count)) }
        if text.lowercased().hasPrefix("www.") { text = String(text.dropFirst(4)) }
        if text.lowercased().hasPrefix("github.com") {
            text = String(text.dropFirst("github.com".count))
            guard let mark = text.first, "/:".contains(mark) else { return nil }
            text = String(text.dropFirst())
        } else if text.split(separator: "/").count != 2 || text.split(separator: "/")[0].contains(".") { return nil }
        let parts = text.split(whereSeparator: { "/?#".contains($0) }).map(String.init)
        guard parts.count >= 2 else { return nil }
        let name = parts[1].hasSuffix(".git") ? String(parts[1].dropLast(4)) : parts[1]
        guard parts[0].range(of: #"^[A-Za-z0-9][A-Za-z0-9-]*$"#, options: .regularExpression) != nil,
              name.range(of: #"^[A-Za-z0-9._-]+$"#, options: .regularExpression) != nil, name != ".", name != ".." else { return nil }
        return (parts[0], name)
    }

    public static let hosts: Set<String> = ["api.github.com", "github.com", "objects.githubusercontent.com", "release-assets.githubusercontent.com"]
    public static func mayVisit(_ url: URL?) -> Bool {
        guard let url, url.scheme == "https", let host = url.host?.lowercased() else { return false }
        return hosts.contains(host) && (url.port == nil || url.port == 443) && url.user == nil
    }

    /// Newest first, with only the releases that hold an IPA, or another file that is asked for.
    public func releases(owner: String, name: String, with wanted: @Sendable (String) -> Bool = GitHub.isForDevices) async throws -> [Release] {
        let url = URL(string: "https://api.github.com/repos/\(owner)/\(name)/releases?per_page=30")!
        let (data, answer) = try await transport.get(url)
        switch answer.statusCode {
        case 200: break
        case 404, 451: throw Trouble(.repositoryGone, about: "\(owner)/\(name)")
        case 403, 429:
            if let found = try await releasesOnPage(owner: owner, name: name, with: wanted) { return found }
            let reset = answer.value(forHTTPHeaderField: "x-ratelimit-reset").flatMap(Double.init)
            throw Trouble(.githubBusy, about: reset.map { String(Int($0)) })
        default: throw Trouble(.offline, technical: "error: GitHub answered \(answer.statusCode)")
        }
        return try Self.read(data, with: wanted)
    }

    /// The same from the page that a browser gets, for when the API is used up. It goes back to the newest one that isn't a prerelease.
    /// Nothing if the page doesn't say.
    private func releasesOnPage(owner: String, name: String, with wanted: @Sendable (String) -> Bool) async throws -> [Release]? {
        guard let (page, answer) = try? await transport.get(URL(string: "https://github.com/\(owner)/\(name)/releases")!) else { return nil }
        if answer.statusCode == 404 { throw Trouble(.repositoryGone, about: "\(owner)/\(name)") }
        guard answer.statusCode == 200 else { return nil }
        let entries = ReleasePage.entries(String(decoding: page, as: UTF8.self)), most = 5
        var found: [Release] = []
        for entry in entries.prefix(most) {
            guard let url = entry.files, let (list, answer) = try? await transport.get(url), answer.statusCode == 200, let all = ReleasePage.files(String(decoding: list, as: UTF8.self), of: entry) else { return nil }
            let files = all.filter { wanted($0.file) }
            guard !files.isEmpty else { continue }
            found.append(Release(tag: entry.tag, title: entry.title ?? entry.tag, date: files.map(\.date).max()!, prerelease: entry.prerelease, notes: entry.notes, files: files))
            if !entry.prerelease { break }
        }
        return found.isEmpty && (entries.isEmpty || entries.count > most) ? nil : found.sorted { $0.date > $1.date }
    }

    /// An IPA, and not one whose name says that it's for something else than an iPhone or iPad.
    public static func isForDevices(_ file: String) -> Bool {
        let name = file.lowercased()
        return name.hasSuffix(".ipa") && !["visionos", "xros", "tvos", "watchos", "macos", "catalyst", "simulator"].contains { name.contains($0) }
    }

    static func read(_ data: Data, with wanted: (String) -> Bool = GitHub.isForDevices) throws -> [Release] {
        struct Listed: Decodable {
            struct Asset: Decodable { var id: Int; var name: String; var size: Int; var updated_at: Date; var browser_download_url: URL; var digest: String?; var state: String? }
            var tag_name: String; var name: String?; var body: String?; var draft: Bool; var prerelease: Bool; var published_at: Date?; var assets: [Asset]
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let listed: [Listed]
        do { listed = try decoder.decode([Listed].self, from: data) } catch { throw Trouble(.offline, technical: "error: GitHub's answer couldn't be read") }
        return listed.filter { !$0.draft }.compactMap { release in
            let files = release.assets.filter { wanted($0.name) && ($0.state ?? "uploaded") == "uploaded" }.map { asset in
                // A rolling tag such as "nightly" keeps its date while its file is replaced, so the file's date counts.
                Build(id: "github-\(asset.id)", file: asset.name, tag: release.tag_name, date: max(asset.updated_at, release.published_at ?? asset.updated_at), prerelease: release.prerelease,
                      notes: release.body, size: asset.size, sha256: asset.digest.flatMap { $0.hasPrefix("sha256:") ? String($0.dropFirst(7)).lowercased() : nil }, download: asset.browser_download_url)
            }
            guard !files.isEmpty else { return nil }
            let title = release.name.flatMap { $0.isEmpty ? nil : $0 } ?? release.tag_name
            return Release(tag: release.tag_name, title: title, date: files.map(\.date).max()!, prerelease: release.prerelease, notes: release.body, files: files)
        }.sorted { $0.date > $1.date }
    }

    /// A small file of a release, or nothing if it isn't there.
    func small(_ path: String) async throws -> Data? {
        let (data, answer) = try await transport.get(URL(string: "https://github.com/\(path)")!)
        switch answer.statusCode {
        case 200: return data
        case 404: return nil
        default: throw Trouble(.offline, technical: "error: GitHub answered \(answer.statusCode)")
        }
    }

    public func download(_ build: Build, to file: URL, progress: @escaping @Sendable (Double) -> Void) async throws {
        guard let url = build.download, Self.mayVisit(url) else { throw Trouble(.damaged, technical: "error: the file isn't on GitHub") }
        try await transport.download(url, to: file, progress: progress)
    }
}

/// The only way DuoLoader reaches the internet. It refuses every host but GitHub's, also when GitHub's answer sends it elsewhere.
public final class GitHubOnly: NSObject, Transport, URLSessionDownloadDelegate, @unchecked Sendable {
    private struct Job { var file: URL; var progress: @Sendable (Double) -> Void; var done: CheckedContinuation<Void, Error>; var trouble: Error? }
    private let lock = NSLock()
    private var jobs: [Int: Job] = [:]
    private var session: URLSession!

    public override init() {
        super.init()
        let settings = URLSessionConfiguration.ephemeral     // no cookies and no cache on disk
        settings.timeoutIntervalForRequest = 30
        settings.httpAdditionalHeaders = ["User-Agent": "DuoLoader", "Accept-Language": "en"]
        settings.httpShouldSetCookies = false
        settings.httpCookieAcceptPolicy = .never
        session = URLSession(configuration: settings, delegate: self, delegateQueue: nil)
    }

    public func get(_ url: URL) async throws -> (Data, HTTPURLResponse) {
        guard GitHub.mayVisit(url) else { throw Trouble(.offline, technical: "error: DuoLoader only connects to GitHub") }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        if url.host == "api.github.com" { request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept") }
        return try await withCheckedThrowingContinuation { done in
            session.dataTask(with: request) { data, answer, error in
                if let data, let answer = answer as? HTTPURLResponse { done.resume(returning: (data, answer)) }
                else { done.resume(throwing: Trouble(.offline, technical: "error: \(error?.localizedDescription ?? "no answer")")) }
            }.resume()
        }
    }

    public func download(_ url: URL, to file: URL, progress: @escaping @Sendable (Double) -> Void) async throws {
        guard GitHub.mayVisit(url) else { throw Trouble(.offline, technical: "error: DuoLoader only connects to GitHub") }
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            let task = session.downloadTask(with: url)
            lock.withLock { jobs[task.taskIdentifier] = Job(file: file, progress: progress, done: done) }
            task.resume()
        }
    }

    public func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(GitHub.mayVisit(request.url) ? request : nil)
    }
    public func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard totalBytesExpectedToWrite > 0 else { return }
        lock.withLock { jobs[downloadTask.taskIdentifier]?.progress }?(Double(totalBytesWritten) / Double(totalBytesExpectedToWrite))
    }
    public func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        lock.withLock {
            guard let job = jobs[downloadTask.taskIdentifier] else { return }
            do {
                let code = (downloadTask.response as? HTTPURLResponse)?.statusCode ?? 0
                guard code == 200 else { throw Trouble(code == 404 ? .noFile : .offline, technical: "error: GitHub answered \(code)") }
                try? FileManager.default.removeItem(at: job.file)
                try FileManager.default.moveItem(at: location, to: job.file)
            } catch { jobs[downloadTask.taskIdentifier]?.trouble = error }
        }
    }
    public func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let job = lock.withLock({ jobs.removeValue(forKey: task.taskIdentifier) }) else { return }
        if let error { job.done.resume(throwing: Trouble(.offline, technical: "error: \(error.localizedDescription)")) }
        else if let trouble = job.trouble { job.done.resume(throwing: trouble) }
        else { job.done.resume() }
    }
}
