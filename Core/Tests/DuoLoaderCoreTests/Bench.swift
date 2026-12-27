import Foundation
import Testing
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import DuoLoaderCore

/// A pretend GitHub, in memory.
final class PretendGitHub: Transport, @unchecked Sendable {
    struct Asset { var id: Int; var name: String; var data: Data; var date: Date; var sha256: String? }
    var releases: [(tag: String, prerelease: Bool, assets: [Asset])] = []
    var repository = "pat/app"
    var status = 200
    var asked = 0, downloads = 0
    var isUnplugged = false
    /// Whether the page that a browser gets can be had, and which parts of it were asked for.
    var hasPage = false, pages: [String] = []

    /// Built like GitHub's own, as it was on 26 December 2026.
    private func page(_ url: URL) -> String {
        let format = ISO8601DateFormatter(), parts = url.pathComponents
        if parts.count == 4 {
            return "<section><h2 class=\"sr-only\">Releases</h2></section>" + releases.map { release in
                """
                <section id="release-\(release.tag)"><div class="d-flex"><relative-time class="no-wrap" datetime="\(format.string(from: release.assets.first?.date ?? Date()))">today</relative-time>
                <span class="f1"><a href="/\(repository)/releases/tag/\(release.tag)" class="Link--primary Link">\(release.tag) &amp; more</a></span>\(release.prerelease ? "<span class=\"Label Label--warning Label--large\">\n  Pre-release\n</span>" : "")</div>
                <div data-pjax="true" data-test-selector="body-content" class="markdown-body tmp-my-3"><p>What changed in \(release.tag)</p>\n<div class="highlight"><pre>x</pre></div>\n<ul>\n<li>One &lt;thing&gt;</li>\n<li>A <strong>Pre-release</strong></li>\n</ul></div>
                <div><include-fragment loading="lazy" src="https://github.com/\(repository)/releases/expanded_assets/\(release.tag)" data-nonce="v2:5"></include-fragment></div></section>
                """
            }.joined()
        }
        guard let release = releases.first(where: { $0.tag == parts.last }) else { return "" }
        return "<ul>" + release.assets.map { asset in
            """
            <li class="Box-row"><a href="/\(repository)/releases/download/\(release.tag)/\(asset.name)" rel="nofollow"><span class="text-bold">\(asset.name)</span></a>
            \(asset.sha256.map { "<span class=\"Truncate-text\">sha256:\($0)</span>" } ?? "")<span>47.9 MB</span><relative-time datetime="\(format.string(from: asset.date))">today</relative-time></li>
            """
        }.joined() + "<li><a href=\"/\(repository)/archive/refs/tags/\(release.tag).zip\">Source code</a></li></ul>"
    }

    func get(_ url: URL) async throws -> (Data, HTTPURLResponse) {
        if url.host == "github.com" { // a small file of a release
            if isUnplugged { throw Trouble(.offline) }
            if !url.path.contains("/download/") {
                pages.append(url.path)
                return (Data((hasPage ? page(url) : "").utf8), HTTPURLResponse(url: url, statusCode: hasPage ? 200 : 429, httpVersion: nil, headerFields: [:])!)
            }
            let parts = url.pathComponents, file = releases.first { $0.tag == parts[parts.count - 2] }?.assets.first { $0.name == parts.last }
            return (file?.data ?? Data(), HTTPURLResponse(url: url, statusCode: file == nil ? 404 : 200, httpVersion: nil, headerFields: [:])!)
        }
        asked += 1
        let format = ISO8601DateFormatter()
        let list = releases.map { release -> [String: Any] in
            ["tag_name": release.tag, "name": release.tag, "body": "What changed in \(release.tag)", "draft": false, "prerelease": release.prerelease, "published_at": format.string(from: release.assets.first?.date ?? Date()),
             "assets": release.assets.map { ["id": $0.id, "name": $0.name, "size": $0.data.count, "updated_at": format.string(from: $0.date), "state": "uploaded", "digest": $0.sha256.map { "sha256:" + $0 } ?? NSNull(),
                                             "browser_download_url": "https://github.com/\(repository)/releases/download/\(release.tag)/\($0.name)"] as [String: Any] }]
        }
        return (try JSONSerialization.data(withJSONObject: list), HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: [:])!)
    }
    func download(_ url: URL, to file: URL, progress: @escaping @Sendable (Double) -> Void) async throws {
        downloads += 1
        if isUnplugged { throw Trouble(.offline) }
        let parts = url.pathComponents
        guard let asset = releases.first(where: { $0.tag == parts[parts.count - 2] })?.assets.first(where: { $0.name == parts.last }) else { throw Trouble(.noFile) }
        try asset.data.write(to: file)
        progress(1)
    }
}

final class Clock: @unchecked Sendable { var time = Date() }

/// A library with pretend devices. Everything in between is real, apart from codesign on Linux.
@MainActor final class Bench {
    let home = FileManager.default.temporaryDirectory.appendingPathComponent("bench-\(UUID().uuidString)")
    let github = PretendGitHub()
    let clock = Clock()
    var notices: [Notice] = []
    var library: Library!
    static let tools = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("tools/pretend")
    private var environment: [String: String] {
        ["HOME": home.path, "PRETEND": home.appendingPathComponent("pretend").path, "PATH": "\(Self.tools.path)/bin:\(Self.tools.path)/linux:/usr/local/bin:/usr/bin:/bin"]
    }

    init(certificateLasting days: Int = 365) throws {
        let pretend = home.appendingPathComponent("pretend")
        try FileManager.default.createDirectory(at: pretend, withIntermediateDirectories: true)
        try certificate("cert", lasting: days); try sh("mv '\(pretend.path)/cert.key' '\(pretend.path)/key.pem'")
        open()
    }
    /// Makes a certificate to sign with. The pretend Mac has it once `certificates` in its world names it.
    func certificate(_ name: String, lasting days: Int) throws {
        try sh("cd '\(home.path)/pretend' && openssl req -x509 -newkey rsa:2048 -nodes -days \(days) -keyout \(name).key -out \(name).pem -subj '/CN=Apple Development: Pat Example/OU=TEAM123456' 2>/dev/null && openssl x509 -in \(name).pem -outform der -out \(name).der")
    }
    var tools: Toolbox { Toolbox(environment: environment) }
    deinit { try? FileManager.default.removeItem(at: home) }

    /// The key that releases are signed with, made when it's first needed, and a list of files signed with it as DuoSign does.
    private(set) lazy var key: String = { (try? sh("cd '\(home.path)' && ssh-keygen -q -t ed25519 -N '' -C x -f key && ssh-keygen -q -t ed25519 -N '' -C x -f other && cat key.pub")) ?? "" }()
    func signed(_ list: String, with name: String = "key", use: String = "duo-release") throws -> [PretendGitHub.Asset] {
        _ = key
        let file = home.appendingPathComponent("checksums.txt")
        try Data(list.utf8).write(to: file)
        try sh("cd '\(home.path)' && rm -f checksums.txt.sig && ssh-keygen -q -Y sign -f \(name) -n \(use) checksums.txt 2>/dev/null")
        return try ["checksums.txt", "checksums.txt.sig"].enumerated().map { .init(id: 9000 + $0.offset, name: $0.element, data: try Data(contentsOf: home.appendingPathComponent($0.element)), date: clock.time) }
    }

    /// Quits DuoLoader and opens it again.
    func open() {
        let clock = clock
        library = Library(folders: Folders(home: home.appendingPathComponent("DuoLoader")), tools: Toolbox(environment: environment), transport: github, key: key, now: { clock.time })
        library.notify = { [weak self] in self?.notices.append($0) }
    }

    @discardableResult func sh(_ line: String) throws -> String {
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/bin/bash"); process.arguments = ["-c", line]; process.environment = environment; process.standardOutput = pipe
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw Trouble(.unknown, technical: line) }
        return String(decoding: data, as: UTF8.self)
    }
    func world(_ changes: String...) throws { try sh("'\(Self.tools.path)/pretend.py' set " + changes.map { "'\($0)'" }.joined(separator: " ")) }

    func ipa(_ version: String, number: String = "1", code: String = "", minimum: String = "17.0", bundle: String = "com.example.app", name: String = "Sample") throws -> Data {
        let id = UUID().uuidString, folder = home.appendingPathComponent("make/\(id)"), app = folder.appendingPathComponent("Payload/Sample.app")
        try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
        let info: [String: Any] = ["CFBundleIdentifier": bundle, "CFBundleName": name, "CFBundleExecutable": "Sample", "CFBundleDisplayName": name, "CFBundleShortVersionString": version, "CFBundleVersion": number, "CFBundleSupportedPlatforms": ["iPhoneOS"],
                                   "MinimumOSVersion": minimum, "UIDeviceFamily": [1, 2], "CFBundleIconName": "AppIcon"]
        try PropertyListSerialization.data(fromPropertyList: info, format: .binary, options: 0).write(to: app.appendingPathComponent("Info.plist"))
        try Data((id + "\0" + code + "\0").utf8).write(to: app.appendingPathComponent("Sample"))
        try sh("cd '\(folder.path)' && zip -qr out.ipa Payload")
        return try Data(contentsOf: folder.appendingPathComponent("out.ipa"))
    }

    private var assets = 0
    func release(_ version: String, tag: String? = nil, prerelease: Bool = false, files: [String] = ["Sample.ipa"], code: String = "", minimum: String = "17.0", bundle: String = "com.example.app") throws {
        assets += 10
        let made = try files.enumerated().map { PretendGitHub.Asset(id: assets + $0.offset, name: $0.element, data: try ipa(version, code: code, minimum: minimum, bundle: bundle), date: clock.time.addingTimeInterval(Double(assets))) }
        github.releases.insert((tag ?? "v\(version)", prerelease, made), at: 0)
    }

    /// Lets time pass and everything that is due happen.
    func later(_ seconds: Double = 0) async {
        clock.time += seconds
        await library.tick(); await library.settle()
    }

    /// Lets days pass an hour at a time, as they do for an app that stays open.
    func hours(_ count: Int) async { for _ in 0..<count { await later(3600) } }

    /// Adds the app from GitHub, on every device in reach.
    @discardableResult func deploy(on kinds: [String] = ["iPhone", "iPad"]) async throws -> UUID {
        await library.start()
        let draft = Draft(library: library)
        await draft.look(at: "https://github.com/pat/app")
        draft.chosen = Set(library.devices.filter { kinds.contains($0.isPad ? "iPad" : "iPhone") }.map(\.id))
        let id = try #require(await draft.finish())
        draft.close()
        await library.settle()
        return id
    }

    struct Installed { var name: String, version: String, data: String, installs: Int, until: String, icon: [String], by: String }
    func on(_ kind: String, _ bundle: String = "com.example.app") throws -> Installed? {
        let world = try JSONSerialization.jsonObject(with: Data(contentsOf: home.appendingPathComponent("pretend/world.json"))) as! [String: Any]
        guard let app = (((world["devices"] as! [String: Any])[kind] as! [String: Any])["apps"] as! [String: Any])[bundle] as? [String: Any] else { return nil }
        return Installed(name: app["name"] as! String, version: app["version"] as! String, data: app["data"] as! String, installs: app["installs"] as! Int, until: app["until"] as! String, icon: app["icon"] as! [String], by: app["by"] as? String ?? "")
    }
    var log: String { (try? String(contentsOf: home.appendingPathComponent("pretend/log"), encoding: .utf8)) ?? "" }
    func place(_ id: UUID, _ kind: String) -> Place { Place(app: id, device: library.devices.first { $0.isPad == (kind == "iPad") }!.id) }
    func copy(_ id: UUID, _ kind: String) -> Copy { library.copy(place(id, kind))! }
    func says(_ id: UUID) -> String { library.line(for: library.app(id)!).text }
    func says(_ id: UUID, _ kind: String) -> String { library.line(for: copy(id, kind), of: library.app(id)!).text }
}
