import Foundation
import Testing
@testable import DuoLoaderCore

/// DuoLoader's own updates, with a pretend GitHub and small folders that stand in for the app.
@MainActor @Suite struct UpdaterTests {
    let bench: Bench, updater: Updater, applications: URL, app: URL
    let seen = Seen()
    final class Seen { var told: [String] = []; var reopened: [URL] = []; var busy = false }

    init() throws {
        bench = try Bench()
        applications = bench.home.appendingPathComponent("Applications"); app = applications.appendingPathComponent("DuoLoader.app")
        try Self.make(app, "1.1.0", bench)
        updater = Self.open(bench, app, "1.1.0", seen)
    }
    static func open(_ bench: Bench, _ app: URL, _ number: String, _ seen: Seen) -> Updater {
        let clock = bench.clock
        let updater = Updater(myself: .init(app: app, identifier: "io.github.derekdefense.duoloader", number: number, system: "26.4.0", key: bench.key), folders: Folders(home: bench.home.appendingPathComponent("DuoLoader")),
                              tools: bench.tools, transport: bench.github, now: { clock.time })
        updater.notify = { seen.told.append($0.number) }; updater.reopen = { seen.reopened.append($0) }; updater.isBusy = { seen.busy }
        return updater
    }
    static func make(_ app: URL, _ number: String, _ bench: Bench, identifier: String = "io.github.derekdefense.duoloader", system: String = "26.0", signed: Bool = true) throws {
        try FileManager.default.createDirectory(at: app.appendingPathComponent("Contents/MacOS"), withIntermediateDirectories: true)
        let info = ["CFBundleIdentifier": identifier, "CFBundleShortVersionString": number, "LSMinimumSystemVersion": system]
        let data = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
        try data.write(to: app.appendingPathComponent("Contents/Info.plist")); try data.write(to: app.appendingPathComponent("Info.plist")) // the second is what the stand-in for codesign reads
        try Data(number.utf8).write(to: app.appendingPathComponent("Contents/MacOS/DuoLoader"))
        if signed { try bench.sh("codesign --sign - '\(app.path)'") }
    }
    func publish(_ tag: String, prerelease: Bool = false, file: String = "DuoLoader.zip", identifier: String = "io.github.derekdefense.duoloader", inside: String? = nil, system: String = "26.0", signed: Bool = true, sum: String? = nil, list: ((String) throws -> [PretendGitHub.Asset])? = nil) throws {
        let work = bench.home.appendingPathComponent("make/\(UUID().uuidString)"), number = inside ?? String(tag.dropFirst())
        try Self.make(work.appendingPathComponent("DuoLoader.app"), number, bench, identifier: identifier, system: system, signed: signed)
        try bench.sh("cd '\(work.path)' && zip -qry out.zip DuoLoader.app")
        let zip = work.appendingPathComponent("out.zip"), real = try String(bench.sh("shasum -a 256 '\(zip.path)'").prefix(64)), sum = sum ?? real
        let signed = try list?(sum) ?? bench.signed("# DerekDefense/DuoLoader \(tag.dropFirst())\n# made from 0123\n\(sum)  DuoLoader.zip\n")
        bench.github.releases.insert((tag, prerelease, [.init(id: bench.github.releases.count + 1, name: file, data: try Data(contentsOf: zip), date: bench.clock.time, sha256: real)] + signed), at: 0)
    }
    var installed: String { (try? String(contentsOf: app.appendingPathComponent("Contents/MacOS/DuoLoader"), encoding: .utf8)) ?? "nothing" }
    func later(_ hours: Double) { bench.clock.time += hours * 3600 }

    @Test func offersOnlyWhatIsNewer() async throws {
        await updater.look(); #expect(updater.found == nil && updater.words.title == "DuoLoader 1.1.0 is the newest version")
        for tag in ["v1.0.2", "v1.1.0", "nightly", "v3.0.0-beta.1", "2.0"] { try publish(tag, inside: "9") }
        try publish("v2.1.0", file: "Something.zip"); try publish("v1.9.0", prerelease: true)
        await updater.look(); #expect(updater.found == nil)
        try publish("v1.2.0"); try publish("v1.10.0"); try publish("v1.3.0")
        await updater.look(); #expect(updater.offer?.number == "1.10.0" && updater.words.title == "DuoLoader 1.10.0 is available" && updater.words.detail == "You have 1.1.0.")
        #expect(updater.offer?.summary == "What changed in v1.10.0" && updater.offer?.page.absoluteString == "https://github.com/DerekDefense/DuoLoader/releases/tag/v1.10.0")
    }

    @Test func prereleasesOnlyForThoseWhoWantThem() async throws {
        try publish("v1.2.0"); try publish("v1.3.0", prerelease: true)
        await updater.look(); #expect(updater.offer?.number == "1.2.0")
        updater.prereleases = true
        await updater.look(); while updater.looking { await Task.yield() }
        #expect(updater.offer?.number == "1.3.0" && updater.words.detail == "A prerelease. You have 1.1.0.")
        #expect(Self.open(bench, app, "1.1.0", seen).prereleases)
    }

    @Test func looksOnceADayAndTellsOnce() async throws {
        await updater.tick(); await updater.tick(); later(23); await updater.tick(); #expect(bench.github.asked == 1)
        try publish("v1.2.0"); later(2); await updater.tick(); #expect(bench.github.asked == 2 && seen.told == ["1.2.0"])
        later(25); await updater.tick(); #expect(bench.github.asked == 3 && seen.told == ["1.2.0"])
        let again = Self.open(bench, app, "1.1.0", seen)      // opened again, it looks, but doesn't repeat itself
        await again.tick(); #expect(bench.github.asked == 4 && again.offer != nil && seen.told == ["1.2.0"])
        again.looksByItself = false; later(50); await again.tick(); #expect(bench.github.asked == 4)
        await again.look(); #expect(bench.github.asked == 5)  // the button always works
    }

    @Test func skippingLastsUntilTheNextOneOrTheButton() async throws {
        try publish("v1.2.0"); await updater.tick(); updater.skip()
        #expect(updater.offer == nil && updater.found != nil && updater.words.title == "You skipped DuoLoader 1.2.0")
        later(25); await updater.tick(); #expect(updater.offer == nil && seen.told == ["1.2.0"])
        await updater.look(); #expect(updater.offer?.number == "1.2.0"); updater.skip()
        try publish("v1.2.1"); later(25); await updater.tick(); #expect(updater.offer?.number == "1.2.1" && seen.told == ["1.2.0", "1.2.1"])
    }

    @Test func putsTheNewOneInPlaceAndOpensIt() async throws {
        try publish("v1.2.0"); await updater.look(); #expect(installed == "1.1.0")
        updater.update(); await updater.finish()
        #expect(installed == "1.2.0" && seen.reopened == [app] && updater.stage == .opening && updater.problem == nil)
        #expect(try FileManager.default.contentsOfDirectory(atPath: applications.path) == ["DuoLoader.app"])
        let new = Self.open(bench, app, "1.2.0", seen); #expect(new.cameFrom == "1.1.0" && new.words.title == "DuoLoader is now 1.2.0")
        #expect(!FileManager.default.fileExists(atPath: bench.home.appendingPathComponent("DuoLoader/Update").path))
        await new.look(); #expect(new.found == nil && Self.open(bench, app, "1.2.0", seen).cameFrom == nil)
    }

    @Test func waitsForWhatIsBeingInstalled() async throws {
        try publish("v1.2.0"); await updater.look(); seen.busy = true; updater.update()
        while updater.stage != .waiting { try await Task.sleep(for: .milliseconds(20)) }
        try await Task.sleep(for: .milliseconds(500)); #expect(installed == "1.1.0" && seen.reopened.isEmpty)
        seen.busy = false; await updater.finish(); #expect(installed == "1.2.0" && seen.reopened == [app])
    }

    /// Whatever is wrong with what arrives, the app that is there stays as it was, and trying again is possible.
    @Test func changesNothingIfAnythingIsWrong() async throws {
        func fails(_ what: Comment, _ problem: (Updater.Problem) -> Bool, _ publish: () throws -> Void) async throws {
            bench.github.releases = []; try publish(); await updater.look(); updater.update(); await updater.finish()
            #expect(updater.problem.map(problem) == true && installed == "1.1.0" && seen.reopened.isEmpty && updater.stage == .resting, what)
        }
        func isDamaged(_ problem: Updater.Problem) -> Bool { if case .damaged = problem { true } else { false } }
        try await fails("another checksum", isDamaged) { try publish("v1.2.0", sum: String(repeating: "a", count: 64)) }
        try await fails("another app", isDamaged) { try publish("v1.2.0", identifier: "com.example.other") }
        try await fails("another version", isDamaged) { try publish("v1.2.0", inside: "1.0.0") }
        try await fails("not signed", isDamaged) { try publish("v1.2.0", signed: false) }
        try await fails("a newer macOS", { $0 == .needsNewerSystem("27.0") }) { try publish("v1.2.0", system: "27.0") }
        #expect(updater.words.title == "DuoLoader 1.2.0 needs macOS 27.0")
        bench.github.releases = []; try publish("v1.2.0"); await updater.look(); bench.github.isUnplugged = true
        updater.update(); await updater.finish(); #expect(updater.problem == .github(Trouble(.offline)) && installed == "1.1.0")
        bench.github.isUnplugged = false; updater.update(); await updater.finish(); #expect(installed == "1.2.0")
    }

    /// Only what is signed with DuoLoader's key, as this very version, is offered at all.
    @Test func offersNothingThatIsNotSigned() async throws {
        func refuses(_ what: Comment, _ list: @escaping (String) throws -> [PretendGitHub.Asset]) async throws {
            bench.github.releases = []; try publish("v1.2.0", list: list); await updater.tick(); await updater.look(); updater.update(); await updater.finish()
            #expect(updater.offer == nil && updater.unsigned == "1.2.0" && !updater.isWorthShowing && seen.told.isEmpty && installed == "1.1.0" && updater.words.title == "DuoLoader 1.2.0 can’t be trusted", what)
        }
        let list = { (sum: String) in "# DerekDefense/DuoLoader 1.2.0\n\(sum)  DuoLoader.zip\n" }
        try await refuses("no list") { _ in [] }
        try await refuses("no signature") { try Array(bench.signed(list($0)).prefix(1)) }
        try await refuses("another key") { try bench.signed(list($0), with: "other") }
        try await refuses("a signature for something else") { try bench.signed(list($0), use: "file") }
        try await refuses("a list that was changed") { var files = try bench.signed(list(String(repeating: "a", count: 64))); files[0].data = Data(list($0).utf8); return files }
        try await refuses("the list of another version") { try bench.signed("# DerekDefense/DuoLoader 1.1.5\n\($0)  DuoLoader.zip\n") }
        try await refuses("the list of another app") { try bench.signed("# DerekDefense/DuoShine 1.2.0\n\($0)  DuoLoader.zip\n") }
        try await refuses("the list of another owner") { try bench.signed("# someone/DuoLoader 1.2.0\n\($0)  DuoLoader.zip\n") }
        try await refuses("a list without the app") { try bench.signed("# DerekDefense/DuoLoader 1.2.0\n\($0)  Something.zip\n") }
        bench.github.releases = []; try publish("v1.2.0"); await updater.look(); #expect(updater.offer?.number == "1.2.0" && updater.unsigned == nil)
        var keyless = updater.myself; keyless.key = ""
        let other = Updater(myself: keyless, folders: Folders(home: bench.home.appendingPathComponent("Keyless")), tools: bench.tools, transport: bench.github)
        await other.look(); #expect(other.offer == nil && other.unsigned == "1.2.0", "a DuoLoader without a key takes nothing")
    }

    /// DuoLight has the same maker, so its builds are checked in the same way. Everyone else's are not.
    @Test func installsDuoLightOnlyIfSigned() async throws {
        bench.github.repository = "DerekDefense/DuoLight"
        func build(_ version: String, _ list: (String) throws -> [PretendGitHub.Asset]) async throws -> Build {
            let data = try bench.ipa(version), file = bench.home.appendingPathComponent("one.ipa"); try data.write(to: file)
            let sum = try String(bench.sh("shasum -a 256 '\(file.path)'").prefix(64))
            bench.github.releases = [("v\(version)", false, [.init(id: Int.random(in: 1...8000), name: "DuoLight.ipa", data: data, date: bench.clock.time, sha256: sum)] + (try list("\(sum)  DuoLight.ipa\n")))]
            return try #require(try await GitHub(transport: bench.github).releases(owner: "DerekDefense", name: "DuoLight").first?.files.first)
        }
        let good = try await build("1.2.0") { try bench.signed("# DerekDefense/DuoLight 1.2.0\n" + $0) }
        #expect(try await bench.library.file(for: good).facts?.version == "1.2.0")
        for list in [{ _ in [] }, { try bench.signed("# DerekDefense/DuoLight 1.3.0\n" + $0, with: "other") }, { try bench.signed("# DerekDefense/DuoLight 1.2.0\n" + $0) }] as [(String) throws -> [PretendGitHub.Asset]] {
            let bad = try await build("1.3.0", list)
            await #expect(throws: Trouble(.unsigned, about: "v1.3.0")) { try await bench.library.file(for: bad) }
        }
        bench.github.repository = "someone/DuoLight"
        let theirs = try await build("1.4.0") { _ in [] }
        #expect(try await bench.library.file(for: theirs).facts != nil)
    }

    @Test func givesTheNewOneToDragIfItCannotReplaceItself() async throws {
        try publish("v1.2.0")
        let elsewhere = Self.open(bench, bench.home.appendingPathComponent("gone/DuoLoader.app"), "1.1.0", seen)
        await elsewhere.look(); elsewhere.update(); await elsewhere.finish()
        guard case .notAllowed(let new)? = elsewhere.problem else { Issue.record("\(String(describing: elsewhere.problem))"); return }
        #expect(FileManager.default.fileExists(atPath: new.appendingPathComponent("Contents/Info.plist").path) && seen.reopened.isEmpty)
        let translocated = Self.open(bench, URL(fileURLWithPath: "/private/var/folders/x/AppTranslocation/1/d/DuoLoader.app"), "1.1.0", seen)
        await translocated.look(); translocated.update(); await translocated.finish(); #expect(translocated.problem == .notMovedYet && bench.github.downloads == 1)
    }

    @Test func staysCalmWithoutGitHub() async throws {
        bench.github.status = 403; await updater.tick(); #expect(updater.lookTrouble?.kind == .githubBusy && seen.told.isEmpty)
        later(0.5); await updater.tick(); #expect(bench.github.asked == 1)
        bench.github.status = 200; later(1); await updater.tick(); #expect(bench.github.asked == 2 && updater.lookTrouble == nil)
    }
}
