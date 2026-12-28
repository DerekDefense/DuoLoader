#if canImport(CryptoKit)
import CryptoKit
#endif
import struct DuoLoaderCore.Toolbox
import Foundation
import Testing
@testable import DuoSignCore

private extension Data { func appending(_ text: String) -> Data { self + Data(text.utf8) } }

/// Touch ID, as it answers. What it "locks" is only turned around.
final class PretendFinger: Finger, @unchecked Sendable {
    var isThere = false, answer: Touch?, reasons: [String] = []
    func lock(_ password: String) throws -> Data { Data(password.utf8.reversed()) }
    func open(_ locked: Data, to reason: String) async -> Touch { reasons.append(reason); return answer ?? .password(String(decoding: locked.reversed(), as: UTF8.self)) }
}

/// A folder like DuoSign's own, with a stand-in for GitHub's tool. The key is a real one, made for the test.
@MainActor final class Bench {
    static let password = "a password' with \"odd\" $signs \\ ü", source = "0123456789abcdef0123456789abcdef01234567"
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("DuoSign \(UUID().uuidString)")
    let pretend = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../pretend").standardizedFileURL
    var know: URL { folder.appendingPathComponent("pretend") }
    let finger = PretendFinger()
    let pauses: [Double]
    lazy var desk = Desk(folder: folder, tools: tools, finger: finger, pauses: pauses)
    /// With the stand-in for codesign, which knows the stand-in for GitHub's tool.
    var tools: Toolbox {
        var environment = ProcessInfo.processInfo.environment; environment["PATH"] = pretend.path + ":" + (environment["PATH"] ?? "/usr/bin:/bin")
        return Toolbox(environment: environment)
    }

    init(signedIn: Bool = true, pauses: [Double] = []) throws {
        self.pauses = pauses
        try FileManager.default.createDirectory(at: know, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: pretend.appendingPathComponent("gh"), to: folder.appendingPathComponent("gh"))
        if signedIn { try say("account", "DerekDefense\n") }
    }
    deinit { try? FileManager.default.removeItem(at: folder) }

    func say(_ name: String, _ text: String = "") throws { try Data(text.utf8).write(to: know.appendingPathComponent(name)) }
    func draft(_ words: String...) async { #expect(await Toolbox().run([pretend.appendingPathComponent("draft").path, folder.path] + words).ok) }
    func file(_ name: String, app: String = "DuoShine", version: String = "1.2.0") -> URL { know.appendingPathComponent("\(app)/\(version)/files/\(name)") }
    func published(_ app: String = "DuoShine", _ version: String = "1.2.0") throws -> (draft: Bool, latest: Bool) {
        let facts = try JSONSerialization.jsonObject(with: Data(contentsOf: know.appendingPathComponent("\(app)/\(version)/release.json"))) as! [String: Any]
        return (facts["draft"] as! Bool, facts["latest"] as? Bool ?? false)
    }
    /// As the apps look at it.
    func isSigned(_ app: String = "DuoShine", _ version: String = "1.2.0", by half: String? = nil) async throws -> Bool {
        let allowed = folder.appendingPathComponent("allowed"); try Data("DerekDefense \(half ?? desk.publicHalf ?? "")\n".utf8).write(to: allowed)
        let list = file("checksums.txt", app: app, version: version)
        return await Toolbox().run(["ssh-keygen", "-Y", "verify", "-f", allowed.path, "-I", "DerekDefense", "-n", "duo-release", "-s", list.path + ".sig"], input: list).ok
    }
    /// The first release that waits, and its check.
    func waiting(_ app: String = "DuoShine") async throws -> Check {
        await desk.start()
        let found = try #require(desk.apps.first { $0.name == app })
        let check = desk.check(try #require(found.waiting.first), of: found); check.pause = .zero
        return check
    }
    func files() throws -> [String: Data] { try Dictionary(uniqueKeysWithValues: FileManager.default.contentsOfDirectory(atPath: file("").path).map { ($0, try Data(contentsOf: file($0))) }) }
    func putBack(_ all: [String: Data]) throws { for (name, data) in all { try data.write(to: file(name)) } }
    func nothingHappened(_ version: String = "1.2.0") throws { #expect(try published("DuoShine", version).draft); #expect(!FileManager.default.fileExists(atPath: file("checksums.txt.sig", version: version).path)) }
}

@MainActor struct TheKey {
    @Test func isMadeOnceAndKeptLocked() async throws {
        let bench = try Bench(), desk = bench.desk, key = bench.folder.appendingPathComponent("key")
        #expect(desk.publicHalf == nil)
        try await desk.makeKey(password: Bench.password)
        let half = try #require(desk.publicHalf)
        #expect(half.wholeMatch(of: /ssh-ed25519 [A-Za-z0-9+\/]{68} DerekDefense releases/) != nil)
        #expect(try FileManager.default.attributesOfItem(atPath: key.path)[.posixPermissions] as? Int == 0o600)
        #expect(!(await Toolbox().run("ssh-keygen", "-y", "-P", "", "-f", key.path)).ok)
        await #expect(throws: Trouble("There is a key already", "It stays as it is.")) { try await desk.makeKey(password: "another password") }
        #expect(Desk(folder: bench.folder).publicHalf == half)
        #expect(try FileManager.default.contentsOfDirectory(atPath: bench.folder.path).sorted() == ["gh", "key", "key.pub", "pretend"])
    }

    @Test func canBePutBackOnAnotherMac() async throws {
        let first = try Bench(), second = try Bench()
        try await first.desk.makeKey(password: Bench.password)
        let copy = "\n" + (try #require(first.desk.secretHalf)).replacingOccurrences(of: "\n", with: " \r\n")     // as a note may give it back
        await #expect(throws: Trouble("That isn’t the key’s password", "Nothing was changed.")) { try await second.desk.restoreKey(copy, password: "not this one") }
        #expect(second.desk.publicHalf == nil)
        await #expect(throws: Trouble.self) { try await second.desk.restoreKey("something else", password: Bench.password) }
        #expect(second.desk.publicHalf == nil && second.desk.secretHalf == nil)
        try await second.desk.restoreKey(copy, password: Bench.password)
        #expect(second.desk.publicHalf == first.desk.publicHalf)
        await second.draft("DuoShine", "1.2.0")
        let check = try await second.waiting()
        await check.start(code: "0123456"); await check.sign(password: Bench.password)
        #expect(try await second.isSigned(by: first.desk.publicHalf))
    }
}

@MainActor struct SigningARelease {
    @Test func isCheckedThenSignedThenPublished() async throws {
        let bench = try Bench()
        try await bench.desk.makeKey(password: Bench.password)
        await bench.draft("DuoShine", "1.1.0", "published"); await bench.draft("DuoShine", "1.2.0"); await bench.draft("DuoLoader", "1.3.0", "prerelease")
        await bench.desk.start()
        #expect(bench.desk.github == .ready(account: "DerekDefense"))
        #expect(bench.desk.apps.map { $0.waiting.map(\.version) } == [["1.3.0"], ["1.2.0"], []])
        #expect(bench.desk.apps[1].published == .init(version: "1.1.0", signature: .none))
        #expect(bench.desk.apps[1].waiting[0].changes == "DuoShine takes only versions that its maker has signed.\n\n- Smaller things")

        let check = try await bench.waiting()
        await check.sign(password: Bench.password)
        #expect(check.stage == .asking); try bench.nothingHappened()             // not before it was checked
        await check.start(code: " 0123456 \n")
        #expect(check.stage == .checked && check.trouble == nil && check.commit == Bench.source)
        #expect(check.proven.count == 4); try bench.nothingHappened()
        await check.sign(password: "not this one")
        #expect(check.stage == .checked && check.trouble?.title == "That isn’t the key’s password"); try bench.nothingHappened()
        await check.sign(password: Bench.password)
        #expect(check.stage == .published && check.trouble == nil)
        #expect(try await bench.isSigned()); #expect(try bench.published() == (false, true))
        await bench.desk.look()
        #expect(bench.desk.apps[1] == .init(project: .init(repository: "DerekDefense/DuoShine"), waiting: [], published: .init(version: "1.2.0", signature: .mine)))
        try Data(contentsOf: bench.file("checksums.txt")).appending("another line\n").write(to: bench.file("checksums.txt")); await bench.desk.look()
        #expect(bench.desk.apps[1].published?.signature == .other)      // a list that was changed after it was signed

        let early = try await bench.waiting("DuoLoader")
        await early.start(code: Bench.source); await early.sign(password: Bench.password)
        #expect(try bench.published("DuoLoader", "1.3.0") == (false, false))       // a prerelease isn't made the newest
    }

    @Test func goesOnWhereItStoppedIfPublishingFails() async throws {
        let bench = try Bench()
        try await bench.desk.makeKey(password: Bench.password); await bench.draft("DuoShine", "1.2.0")
        try Data().write(to: bench.know.appendingPathComponent("DuoShine/1.2.0/stuck"))
        let check = try await bench.waiting()
        await check.start(code: "0123456"); await check.sign(password: Bench.password)
        #expect(check.stage == .checked && check.trouble?.title == "DuoSign can’t tell whether it’s published")
        #expect(check.need == .nothing)      // it's signed, so nothing has to be typed again
        await check.sign()
        #expect(check.stage == .published); #expect(try await bench.isSigned())
    }

    @Test func aShortTroubleWithTheConnectionIsNoTrouble() async throws {
        let bench = try Bench(pauses: [0, 0, 0]), release = bench.know.appendingPathComponent("DuoShine/1.2.0")
        try await bench.desk.makeKey(password: Bench.password); await bench.draft("DuoShine", "1.2.0")
        try bench.say("hiccups", "2"); let check = try await bench.waiting()
        try bench.say("hiccups", "3"); await check.start(code: "0123456")
        #expect(check.stage == .checked && check.trouble == nil && check.proven.count == 4)
        try bench.say("hiccups", "50"); await check.sign(password: Bench.password)
        #expect(check.stage == .checked && check.need == .nothing); #expect(check.trouble == Trouble("GitHub doesn’t answer", "Check that this Mac is online, then try again.")); try bench.nothingHappened()
        // GitHub is busy at first. Then it publishes, but the answer gets lost.
        try bench.say("hiccups", "2")
        for name in ["stuck", "answer is lost"] { try Data().write(to: release.appendingPathComponent(name)) }
        await check.sign()
        #expect(check.stage == .published && check.trouble == nil); #expect(try await bench.isSigned()); #expect(!FileManager.default.fileExists(atPath: release.appendingPathComponent("answer is lost").path))
    }

    @Test func isPublishedOnlyAsItWasChecked() async throws {
        let bench = try Bench(), release = bench.know.appendingPathComponent("DuoShine/1.2.0")
        try await bench.desk.makeKey(password: Bench.password); await bench.draft("DuoShine", "1.2.0")
        for (moment, title) in [("changes before", "The files on GitHub aren’t the ones that were checked"), ("changes after", "Someone changed DuoShine 1.2.0 after it was published")] {
            let check = try await bench.waiting(), before = try bench.files()
            await check.start(code: "0123456"); try Data().write(to: release.appendingPathComponent(moment)); await check.sign(password: Bench.password)
            #expect(check.stage == .refused(.list) && check.trouble?.title == title); #expect(try bench.published().draft)
            await check.sign(password: Bench.password); #expect(check.stage == .refused(.list))
            try bench.putBack(before); await bench.desk.look()
        }
        // It worked, but the answer got lost, and then the files changed. It doesn't say that nothing was published, and hides it again.
        let lost = try await bench.waiting(), before = try bench.files()
        await lost.start(code: "0123456"); try Data().write(to: release.appendingPathComponent("answer is lost")); await lost.sign(password: Bench.password)
        #expect(lost.stage == .checked); #expect(try !bench.published().draft)
        try Data("another file".utf8).write(to: bench.file("install.sh")); await lost.sign(password: Bench.password)
        #expect(lost.stage == .refused(.list) && lost.trouble?.title == "Someone changed DuoShine 1.2.0 after it was published"); #expect(try bench.published().draft)
        try bench.putBack(before); await bench.desk.look()
        // The same without a change. Trying again only finds out.
        let check = try await bench.waiting()
        await check.start(code: "0123456"); try Data().write(to: release.appendingPathComponent("answer is lost")); await check.sign(password: Bench.password)
        #expect(check.stage == .checked && check.trouble?.title == "DuoSign can’t tell whether it’s published")
        await check.sign(password: Bench.password); #expect(check.stage == .published && check.trouble == nil); #expect(try await bench.isSigned())
        await bench.desk.look(); #expect(bench.desk.apps[1].published?.signature == .mine)
        try Data("another file".utf8).write(to: bench.file("install.sh")); await bench.desk.look()
        #expect(bench.desk.apps[1].published?.signature == .other)
    }

    @Test(arguments: ["another source", "another app", "another owner", "a changed file", "an extra file", "a missing file", "no proof", "no list"]) func isRefused(what: String) async throws {
        let bench = try Bench(), files = FileManager.default
        try await bench.desk.makeKey(password: Bench.password); await bench.draft("DuoShine", "1.2.0")
        let list = bench.file("checksums.txt")
        switch what {
        case "another app": try Data(String(contentsOf: list, encoding: .utf8).replacingOccurrences(of: "/DuoShine", with: "/DuoLight").utf8).write(to: list)
        case "another owner": try Data(String(contentsOf: list, encoding: .utf8).replacingOccurrences(of: "# DerekDefense/", with: "# someone/").utf8).write(to: list)
        case "a changed file": try Data("changed".utf8).write(to: bench.file("install.sh"))
        case "an extra file": try Data("more".utf8).write(to: bench.file("more.exe"))
        case "a missing file": try files.removeItem(at: bench.file("install.sh"))
        case "no proof": try files.removeItem(at: bench.know.appendingPathComponent("DuoShine/1.2.0/proof/duoshine-steamos.tar.gz"))
        case "no list": try files.removeItem(at: list)
        default: break
        }
        let check = try await bench.waiting()
        await check.start(code: what == "another source" ? "abcdef0" : "0123456")
        #expect(check.stage == .refused(what == "no proof" ? .proof : .list)); #expect(check.trouble != nil)
        await check.sign(password: Bench.password)
        #expect(check.stage != .published); #expect(try bench.published().draft)
        #expect(!files.fileExists(atPath: bench.file("checksums.txt.sig").path))
    }

    @Test func aCodeIsSevenLettersOrMore() {
        #expect(Check.code(in: "1A2B3C4 ") == "1a2b3c4")
        for text in ["", "1a2b3c", "1.2.0", "release", Bench.source + "0"] { #expect(Check.code(in: text) == nil) }
    }
}

@MainActor struct AFinger {
    @Test func signsOnceThePasswordWasTyped() async throws {
        let bench = try Bench(), locked = bench.folder.appendingPathComponent("password.locked"), files = FileManager.default
        func next(_ version: String, isNew: Bool = true) async throws -> Check { if isNew { await bench.draft("DuoShine", version) }; await bench.desk.look(); let check = try await bench.waiting(); await check.start(code: "0123456"); return check }
        try await bench.desk.makeKey(password: Bench.password)
        let without = try await next("1.2.0")
        #expect(!without.canKeep)            // no reader
        await without.sign(password: Bench.password, keep: without.canKeep); #expect(!files.fileExists(atPath: locked.path))

        bench.finger.isThere = true
        let first = try await next("1.3.0")
        #expect(first.need == .password && first.canKeep)
        await first.sign(password: "not this one", keep: true); #expect(!files.fileExists(atPath: locked.path))
        await first.sign(password: Bench.password, keep: true); #expect(first.stage == .published)
        #expect(try files.attributesOfItem(atPath: locked.path)[.posixPermissions] as? Int == 0o600)
        await bench.desk.look(); #expect(bench.desk.takesFinger && bench.finger.reasons.isEmpty)

        let second = try await next("1.4.0")
        #expect(second.need == .finger); await second.sign(password: ""); #expect(second.stage == .checked); try bench.nothingHappened("1.4.0")
        bench.finger.answer = .cancelled; await second.signWithFinger()
        #expect(second.stage == .checked && second.need == .password && second.trouble == nil); try bench.nothingHappened("1.4.0")
        #expect(second.canTouch && !second.canKeep)      // the password now, or the finger once more
        bench.finger.answer = nil; await second.signWithFinger()
        #expect(second.stage == .published && second.trouble == nil); #expect(try await bench.isSigned("DuoShine", "1.4.0"))
        #expect(bench.finger.reasons == ["sign and publish DuoShine 1.4.0", "sign and publish DuoShine 1.4.0"])

        bench.finger.isThere = false         // a closed lid
        let closed = try await next("1.5.0"); #expect(closed.need == .password && !closed.canKeep); closed.close(); bench.finger.isThere = true
        let changed = try await next("1.5.0", isNew: false)
        bench.finger.answer = .lost; await changed.signWithFinger()
        #expect(changed.need == .password && changed.canKeep && changed.trouble?.title == "Touch ID can’t open the key any more"); #expect(!files.fileExists(atPath: locked.path))
        bench.finger.answer = nil; await changed.sign(password: Bench.password, keep: true)
        #expect(changed.stage == .published); await bench.desk.look(); #expect(bench.desk.takesFinger)

        try Data("another password".utf8.reversed()).write(to: locked)
        let wrong = try await next("1.6.0"); await wrong.signWithFinger()
        #expect(wrong.stage == .checked && wrong.need == .password); #expect(!files.fileExists(atPath: locked.path)); try bench.nothingHappened("1.6.0")
        await wrong.sign(password: Bench.password, keep: true); await bench.desk.look(); #expect(bench.desk.takesFinger)
        bench.desk.forgetPassword(); #expect(!bench.desk.takesFinger); #expect(!files.fileExists(atPath: locked.path))
        let last = try await next("1.7.0"); #expect(last.need == .password && last.canKeep && !last.canTouch)
        await last.sign(password: Bench.password, keep: true); #expect(last.stage == .published)

        // Cancelled, then the password: the finger still does the next one, without being turned on again.
        let other = try await next("1.8.0"); bench.finger.answer = .usePassword; await other.signWithFinger()
        #expect(other.need == .password && other.canTouch); await other.sign(password: Bench.password, keep: other.canKeep); #expect(other.stage == .published)
        let after = try await next("1.9.0"); #expect(after.need == .finger)

        // Asked for once more after it was cancelled, and what it opens isn't the password any more.
        bench.finger.answer = .cancelled; await after.signWithFinger(); try Data("another password".utf8.reversed()).write(to: locked)
        bench.finger.answer = nil; await after.signWithFinger()
        #expect(after.stage == .checked && after.need == .password && !after.canTouch); #expect(!files.fileExists(atPath: locked.path)); try bench.nothingHappened("1.9.0")
    }

    #if canImport(LocalAuthentication)
    /// With a key that isn't in the enclave, because that takes a finger.
    @Test func opensOnlyWithItsOwnKey() throws {
        let key = P256.KeyAgreement.PrivateKey(), other = P256.KeyAgreement.PrivateKey()
        let file = try JSONEncoder().encode(Locked(Bench.password, for: key.publicKey, held: Data()))
        #expect(!String(decoding: file, as: UTF8.self).contains("odd"))
        let locked = try JSONDecoder().decode(Locked.self, from: file)
        #expect(try locked.open { try key.sharedSecretFromKeyAgreement(with: $0) } == Bench.password)
        #expect(throws: (any Error).self) { try locked.open { try other.sharedSecretFromKeyAgreement(with: $0) } }
    }
    #endif
}

@MainActor struct AddingAProject {
    static let ready = "jobs:\n  release:\n    steps:\n      - uses: actions/attest-build-provenance@v3\n      - run: gh release create \"v$version\" --draft files/*\n"

    @Test(arguments: ["https://github.com/DerekDefense/NewApp", "github.com/DerekDefense/NewApp.git", " https://github.com/DerekDefense/NewApp/releases?page=2 ", "DerekDefense/NewApp", "NewApp"]) func readsLinks(text: String) {
        #expect(Project.repository(in: text, account: "DerekDefense") == "DerekDefense/NewApp")
    }
    @Test func onlyOfGitHub() { for text in ["", "a new app", "https://example.com/DerekDefense/NewApp", "https://github.com/DerekDefense", "..", "-- x"] { #expect(Project.repository(in: text, account: "DerekDefense") == nil) } }

    @Test func seesWhatIsThereAndWhatIsMissing() throws {
        let own = try String(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../../.github/workflows/release.yml").standardizedFileURL, encoding: .utf8)
        #expect(Found("a/b", workflows: ["on: push", own]).isReady && Found("a/b", workflows: [Self.ready]).isReady && Found("a/b", workflows: ["- uses: 'actions/attest@v4'", "  draft: true"]).isReady)
        for text in ["", "# uses: actions/attest@v4\n # draft: true", "uses: actions/checkout@v6\nrun: gh release edit v1 --draft=false\ndraft: false"] { let found = Found("a/b", workflows: [text]); #expect(!found.provesFiles && !found.waitsAsDraft) }
        #expect(Found("a/b", workflows: []).instructions(publicHalf: "ssh-ed25519 AAAA").contains("draft") && !Found("a/b", workflows: [Self.ready]).instructions(publicHalf: "ssh-ed25519 AAAA").contains("draft"))
    }

    @Test func isRememberedSignedAndTakenAway() async throws {
        let bench = try Bench(), desk = bench.desk
        try await desk.makeKey(password: Bench.password); await desk.start()
        await bench.draft("NewApp", "2.0.0", "unlisted"); try bench.say("NewApp/workflow.yml", Self.ready)
        for (text, title) in [("no link", "That isn’t a link to a project on GitHub"), ("DuoShine", "DerekDefense/DuoShine is here already"), ("Nothing", "There is no DerekDefense/Nothing on GitHub"), ("someone/NewApp", "You can’t publish for someone/NewApp")] {
            do { _ = try await desk.find(text); Issue.record("\(text) was found") } catch { #expect(error.title == title) }
        }
        let found = try await desk.find("https://github.com/DerekDefense/NewApp")
        #expect(found.isReady && desk.apps.count == 3); try await desk.add(found); try await desk.add(found)
        #expect(desk.apps.count == 4 && desk.apps[3].isAdded && desk.apps[3].waiting.map(\.version) == ["2.0.0"])

        let again = Desk(folder: bench.folder, tools: bench.tools, pauses: []); await again.start(); #expect(again.apps == desk.apps)
        let wrong = again.check(again.apps[3].waiting[0], of: again.apps[3]); await wrong.start(code: "abcdef0")
        #expect(wrong.stage == .refused(.list) && wrong.trouble?.title == "The code doesn’t match")

        try Data().write(to: bench.know.appendingPathComponent("NewApp/2.0.0/stuck"))
        for title in ["DuoSign can’t tell whether it’s published", nil] {          // the second one starts from the beginning, with a list there
            let check = again.check(again.apps[3].waiting[0], of: again.apps[3]); check.pause = .zero
            await check.start(code: "0123456"); #expect(check.stage == .checked && check.commit == Bench.source && check.proven == ["NewApp.ipa", "NewApp.zip"])
            await check.sign(password: Bench.password); #expect(check.trouble?.title == title); check.close(); await again.look()
        }
        #expect(try await bench.isSigned("NewApp", "2.0.0")); #expect(try bench.published("NewApp", "2.0.0") == (false, true))
        #expect(again.apps[3].published == .init(version: "2.0.0", signature: .mine))
        let sums = try String(contentsOf: bench.file("checksums.txt", app: "NewApp", version: "2.0.0"), encoding: .utf8).components(separatedBy: "\n")
        #expect(sums[0...1] == ["# DerekDefense/NewApp 2.0.0", "# made from \(Bench.source)"] && sums.count == 5 && sums[2].hasSuffix("  NewApp.ipa"))

        again.remove(again.apps[0]); again.remove(again.apps[3]); #expect(again.apps.map(\.name) == ["DuoLoader", "DuoShine", "DuoLight"])
        #expect(Desk(folder: bench.folder).apps.count == 3)
    }
    @Test func isNotSignedWithoutGitHubsProof() async throws {
        let bench = try Bench(), desk = bench.desk
        try await desk.makeKey(password: Bench.password); await bench.draft("NewApp", "2.0.0", "unlisted"); await desk.start()
        let found = try await desk.find("NewApp"); #expect(!found.provesFiles && !found.waitsAsDraft); try await desk.add(found)
        try Data("changed".utf8).write(to: bench.file("NewApp.ipa", app: "NewApp", version: "2.0.0"))
        let check = desk.check(desk.apps[3].waiting[0], of: desk.apps[3]); await check.start(code: "0123456"); await check.sign(password: Bench.password)
        #expect(check.stage == .refused(.proof)); #expect(try bench.published("NewApp", "2.0.0").draft)
        #expect(!FileManager.default.fileExists(atPath: bench.file("checksums.txt", app: "NewApp", version: "2.0.0").path))
    }
    @Test func thatCannotBeSeenDoesNotHideTheOthers() async throws {
        let bench = try Bench(), desk = bench.desk
        await bench.draft("DuoShine", "1.2.0"); await bench.draft("NewApp", "2.0.0"); await desk.start(); try await desk.add(desk.find("NewApp"))
        try FileManager.default.removeItem(at: bench.know.appendingPathComponent("NewApp")); await desk.look()
        #expect(desk.apps.map(\.isMissing) == [false, false, false, true] && desk.trouble == nil && desk.apps[1].waiting.count == 1)
    }
}

@MainActor struct SigningIn {
    @Test func showsTheCodeAndGoesOnOnceItWasEntered() async throws {
        let bench = try Bench(signedIn: false), desk = bench.desk
        await bench.draft("DuoLight", "1.2.0"); await desk.start()
        #expect(desk.github == .signedOut)
        let signingIn = Task { await desk.signIn() }
        for _ in 0..<100 where desk.github != .waiting(code: "1A2B-3C4D") { try await Task.sleep(for: .milliseconds(100)) }
        #expect(desk.github == .waiting(code: "1A2B-3C4D"))
        try bench.say("entered"); await signingIn.value
        #expect(desk.github == .ready(account: "DerekDefense") && desk.trouble == nil)
        #expect(desk.apps[2].waiting.map(\.version) == ["1.2.0"])
        await desk.signOut()
        #expect(desk.github == .signedOut && desk.apps[2].waiting.isEmpty)
    }
    @Test func signingOutIsConfirmed() async throws {
        let bench = try Bench(), desk = bench.desk; await desk.start(); try bench.say("stays"); await desk.signOut()
        #expect(desk.github == .ready(account: "DerekDefense") && desk.trouble?.title == "You’re still signed in")
        await desk.signOut(); #expect(desk.github == .signedOut && desk.trouble == nil)
    }
    @Test func aToolThatWasChangedIsNotUsed() async throws {
        let bench = try Bench(), tool = bench.folder.appendingPathComponent("gh"), real = try Data(contentsOf: tool)
        func change() throws { try real.appending("# another line\n").write(to: tool); try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tool.path) }
        try await bench.desk.makeKey(password: Bench.password); await bench.draft("DuoShine", "1.2.0")
        let check = try await bench.waiting(); try change(); await check.start(code: "0123456")
        #expect(check.stage == .asking && check.trouble?.title == "GitHub’s tool was changed" && !FileManager.default.fileExists(atPath: tool.path))
        await bench.desk.look(); #expect(bench.desk.github == .signedOut && bench.desk.trouble?.title == "GitHub’s tool was changed")
        try change(); let again = Desk(folder: bench.folder, tools: bench.tools, pauses: []); await again.start()
        #expect(again.github == .signedOut && again.trouble?.title == "GitHub’s tool was changed" && !FileManager.default.fileExists(atPath: tool.path))
    }
    @Test func canBeRefusedOrTakenBack() async throws {
        let bench = try Bench(signedIn: false), desk = bench.desk
        await desk.start(); let first = Task { await desk.signIn() }
        for _ in 0..<100 where desk.github != .waiting(code: "1A2B-3C4D") { try await Task.sleep(for: .milliseconds(100)) }
        first.cancel(); await first.value
        #expect(desk.github == .signedOut && desk.trouble == nil)
        try bench.say("refused"); await desk.signIn()
        #expect(desk.github == .signedOut && desk.trouble?.title == "You’re not signed in to GitHub")
    }
    @Test func goesOnWhenTheMacIsOnlineAgain() async throws {
        let bench = try Bench(), desk = bench.desk
        try bench.say("offline"); await desk.start(); #expect(desk.github == .signedOut)
        try FileManager.default.removeItem(at: bench.know.appendingPathComponent("offline"))
        await desk.look(); #expect(desk.github == .ready(account: "DerekDefense"))
    }

    @Test func saysSoWhenGitHubDoesNotAnswer() async throws {
        let bench = try Bench(); await bench.desk.start(); try bench.say("offline"); await bench.desk.look()
        #expect(bench.desk.trouble?.title == "GitHub doesn’t answer")
    }
}

/// GitHub's own tool, with stand-ins for what fetches it. The Mac test fetches the real one.
@MainActor struct FetchingTheTool {
    @Test(arguments: [true, false]) func onlyIfAppleVouchesForIt(isReal: Bool) async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("DuoSign \(UUID().uuidString)"), bin = folder.appendingPathComponent("bin"), files = FileManager.default
        defer { try? files.removeItem(at: folder) }
        try files.createDirectory(at: bin, withIntermediateDirectories: true)
        for (name, text) in ["curl": #"case "$*" in *redirect_url*) printf https://github.com/cli/cli/releases/tag/v2.99.0 ;; *) while [ "$1" != -o ]; do shift; done; echo "$3" >"$2" ;; esac"#,
                             "ditto": #"for kind in arm64 amd64; do mkdir -p "$4/gh_2.99.0_macOS_$kind/bin"; echo tool >"$4/gh_2.99.0_macOS_$kind/bin/gh"; chmod +x "$4/gh_2.99.0_macOS_$kind/bin/gh"; done"#,
                             "codesign": isReal ? #"case "$*" in *VEKTX9H2N7*) exit 0 ;; esac; exit 1"# : "exit 3"] {
            #expect(files.createFile(atPath: bin.appendingPathComponent(name).path, contents: Data("#!/bin/sh\n\(text)\n".utf8), attributes: [.posixPermissions: 0o755]))
        }
        var environment = ProcessInfo.processInfo.environment; environment["PATH"] = bin.path + ":" + (environment["PATH"] ?? "/usr/bin:/bin")
        let hub = Hub(folder: folder, tools: Toolbox(environment: environment), pauses: [])
        if isReal { try await hub.fetchTool() } else { await #expect(throws: Trouble("This isn’t GitHub’s tool", "Apple doesn’t confirm that GitHub made it, so it was thrown away.")) { try await hub.fetchTool() } }
        #expect(hub.hasTool == isReal)
    }
}
