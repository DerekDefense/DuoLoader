import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import DuoLoaderCore

/// GitHub's API answers 60 questions an hour for one network address. Behind a VPN, others may have used them up.
@MainActor struct ReleasePageTests {
    @Test func addsAnAppAndItsUpdateWhileTheAPIRefuses() async throws {
        let b = try Bench(); try b.release("1.0")
        b.github.status = 403; b.github.hasPage = true
        let id = try await b.deploy(); b.library.trustDone(id)
        #expect(b.says(id) == "Up to date" && b.library.app(id)?.trouble == nil)
        #expect(try b.on("iPhone")?.version == "1.0" && b.on("iPad")?.version == "1.0")
        #expect(b.github.pages == ["/pat/app/releases", "/pat/app/releases/expanded_assets/v1.0"])

        // The API answers again, with a number for the same file. That's no update.
        b.github.status = 200; await b.later(3700); await b.later(3700)
        #expect(b.says(id) == "Up to date" && !b.library.canUpdate(b.library.app(id)!))
        #expect(b.github.downloads == 1 && b.github.pages.count == 2)

        try b.release("1.1"); await b.later(3700); b.library.update(id); await b.library.settle()
        #expect(try b.on("iPhone")?.version == "1.1")
        // And the other way round: known from the API, then seen on the page.
        b.github.status = 429; await b.later(3700)
        #expect(b.says(id) == "Up to date" && b.library.checkTrouble == nil && b.github.downloads == 2)
        try b.release("1.2"); await b.later(3700); b.library.update(id); await b.library.settle()
        #expect(try b.on("iPhone")?.version == "1.2" && b.on("iPhone")?.installs == 3)
    }

    @Test func aSkippedBuildStaysSkipped() async throws {
        let b = try Bench(); try b.release("1.0")
        let id = try await b.deploy(); b.library.trustDone(id)
        b.github.hasPage = true; b.github.status = 403; try b.release("1.1"); await b.later(3700)
        #expect(b.library.canUpdate(b.library.app(id)!))
        b.library.skip(id); #expect(!b.library.canUpdate(b.library.app(id)!))
        b.github.status = 200; await b.later(3700); #expect(!b.library.canUpdate(b.library.app(id)!))
        #expect(b.says(id) == "1.1 was skipped" && b.library.app(id)?.latest.title == "1.1")
    }

    /// Files from before GitHub gave checksums.
    @Test func knowsAFileWithoutAChecksum() async throws {
        let b = try Bench(); try b.release("1.0"); b.github.releases[0].assets[0].sha256 = nil
        b.github.status = 403; b.github.hasPage = true
        let id = try await b.deploy(); b.library.trustDone(id); #expect(b.library.app(id)?.latest.sha256 == nil)
        b.github.status = 200; b.github.releases[0].assets[0].date += 2; await b.later(3700)
        #expect(b.says(id) == "Up to date")
        b.github.releases[0].assets[0].date += 3600; await b.later(7300)
        #expect(b.library.canUpdate(b.library.app(id)!))
    }

    @Test func readsWhatTheAPIWouldHaveSaid() async throws {
        let b = try Bench(); try b.release("1.0"); try b.release("1.1"); try b.release("2.0", prerelease: true, files: ["Sample.ipa", "Sample-tvOS.ipa", "notes.txt"])
        let github = GitHub(transport: b.github), known = try await github.releases(owner: "pat", name: "app")
        b.github.status = 429; b.github.hasPage = true
        let read = try await github.releases(owner: "pat", name: "app")
        #expect(read.map(\.tag) == ["v2.0", "v1.1"] && read.map(\.prerelease) == [true, false])      // 1.0 isn't needed
        for (one, other) in zip(read, known) {
            #expect(one.date == other.date && one.files.map(\.file) == ["Sample.ipa"] && one.files.map(\.sha256) == other.files.map(\.sha256) && one.files.map(\.download) == other.files.map(\.download))
            #expect(one.files[0].isSame(as: other.files[0]) && one.files[0].date == other.files[0].date)
        }
        #expect(read[0].title == "v2.0 & more" && read[0].notes == "What changed in v2.0\n\n```\nx\n```\n\n- One <thing>\n- A **Pre-release**")
        #expect(b.github.pages.count == 3)
    }

    @Test func saysWhatItSaidBeforeIfThePageIsNoUseEither() async throws {
        let b = try Bench(); try b.release("1.0"); b.github.status = 403
        let github = GitHub(transport: b.github)
        await #expect { _ = try await github.releases(owner: "pat", name: "app") } throws: { ($0 as? Trouble)?.kind == .githubBusy }
        let entry = ReleasePage.Entry(path: "pat/app", link: "v1.0", title: nil, date: nil, prerelease: false, notes: nil)
        #expect(ReleasePage.entries("<html>Something else entirely</html>").isEmpty && ReleasePage.files("<html>Something else</html>", of: entry) == nil)
        #expect(ReleasePage.files("<li><a href=\"/pat/app/archive/refs/tags/v1.0.zip\">Source code</a></li>", of: entry) == [])
        // A page can't send DuoLoader elsewhere: links to other places aren't taken for files.
        #expect(ReleasePage.files("<li><a href=\"/pat/app/archive/v1.0.zip\"></a></li><li><a href=\"https://github.com/other/app/releases/download/v1.0/a.ipa\"></a></li>", of: entry) == [])
        #expect(ReleasePage.entries("<include-fragment src=\"https://evil.example/pat/app/releases/expanded_assets/v1.0\">").isEmpty)
    }

    @Test func readsTagsWithOtherSigns() {
        let page = "<include-fragment src=\"https://github.com/pat/app/releases/expanded_assets/beta%2F1.0%2B2\">", entry = ReleasePage.entries(page).first
        #expect(entry?.tag == "beta/1.0+2" && entry?.files?.absoluteString == "https://github.com/pat/app/releases/expanded_assets/beta%2F1.0%2B2")
        let files = entry.flatMap { ReleasePage.files("<li><a href=\"/pat/app/releases/download/beta/1.0%2B2/My%20App.ipa\"></a><relative-time datetime=\"2026-12-26T03:19:18Z\"></li>", of: $0) }
        #expect(files?.first?.file == "My App.ipa" && files?.first?.tag == "beta/1.0+2")
    }

    /// GitHub's page as it is today, compared with its API. Only run where asked: DUOLOADER_REAL_GITHUB=1 tools/check --filter realPage
    @Test(.enabled(if: ProcessInfo.processInfo.environment["DUOLOADER_REAL_GITHUB"] != nil), arguments: ["DuoLight", "DuoShine", "DuoLoader"]) func realPage(name: String) async throws {
        struct Refused: Transport {
            let real = GitHubOnly()
            func get(_ url: URL) async throws -> (Data, HTTPURLResponse) {
                url.host == "api.github.com" ? (Data(), HTTPURLResponse(url: url, statusCode: 403, httpVersion: nil, headerFields: nil)!) : try await real.get(url)
            }
            func download(_ url: URL, to file: URL, progress: @escaping @Sendable (Double) -> Void) async throws { try await real.download(url, to: file, progress: progress) }
        }
        let read = try #require(try await GitHub(transport: Refused()).releases(owner: "derekdefense", name: name) { _ in true }.first)
        print("real: \(read.title), \(read.date), \(read.files.map { "\($0.file) \($0.sha256?.prefix(8) ?? "-")" }.joined(separator: ", "))\n\(read.notes ?? "no notes")")
        let known = try #require(try await GitHub(transport: GitHubOnly()).releases(owner: "derekdefense", name: name) { _ in true }.first { !$0.prerelease })
        #expect(read.tag == known.tag && read.title == known.title && read.files.count == known.files.count)
        for file in known.files { #expect(read.files.contains { $0.isSame(as: file) && $0.file == file.file && $0.download == file.download && abs($0.date.timeIntervalSince(file.date)) < 60 }, "\(file.file)") }
    }
}
