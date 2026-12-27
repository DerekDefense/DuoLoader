import Foundation
import Testing
@testable import DuoLoaderCore

/// When signing ends, why, and what can be done about it.
@MainActor @Suite struct EndingTests {
    private func asked(_ b: Bench) -> Int { b.log.components(separatedBy: "asked for a profile").count - 1 }
    private func line(_ b: Bench, _ id: UUID) -> Line { b.library.line(for: b.copy(id, "iPhone"), of: b.library.app(id)!) }
    /// An app on the iPhone, signed with a paid account and a certificate that is over before the profile.
    private func deployed(certificateLasting days: Int) async throws -> (Bench, UUID) {
        let b = try Bench(certificateLasting: days); try b.release("1.0"); try b.world("free=false", "days=365")
        return (b, try await b.deploy(on: ["iPhone"]))
    }

    @Test func saysWhichOfTheTwoEnds() async throws {
        let (b, id) = try await deployed(certificateLasting: 53)
        #expect(b.copy(id, "iPhone").ends == .certificate && b.says(id) == "Up to date")
        let day = Words.day(b.copy(id, "iPhone").until!, from: b.clock.time)
        #expect(line(b, id).text == "1.0" && line(b, id).detail == "Signed until \(day), when your signing certificate ends")

        let other = try Bench(); try other.release("1.0")
        let app = try await other.deploy(on: ["iPhone"]); other.library.trustDone(app)
        #expect(other.copy(app, "iPhone").ends == .permission && line(other, app).detail?.hasSuffix("when Apple’s permission for the app ends") == true)
    }

    /// Two months before the end, whoever renews by hand is told why the date stays, at once and without Xcode. A month before, it's said anyway.
    @Test func tellsWhatToDoInsteadOfRenewingOverAndOver() async throws {
        let (b, id) = try await deployed(certificateLasting: 53)
        b.library.renew(b.place(id, "iPhone")); await b.library.settle()
        let day = Words.day(b.copy(id, "iPhone").until!, from: b.clock.time)
        #expect(b.says(id) == "Your signing certificate ends \(day)" && line(b, id) == b.library.line(for: b.library.app(id)!))
        #expect(line(b, id).tone == .news && line(b, id).actions == [.openXcode, .renew] && line(b, id).detail?.contains("Manage Certificates") == true)
        await b.hours(7)
        #expect(b.says(id) == "Up to date" && asked(b) == 1)

        b.clock.time += 26 * 86400; await b.hours(20)
        #expect(b.says(id).hasPrefix("Your signing certificate ends") && line(b, id).text == "1.0" && b.library.newsworthy.count == 1)
        // An update doesn't ask Xcode for a signature either that can't be better.
        try b.release("1.1"); await b.library.check(); await b.library.settle()
        #expect(b.says(id) == "1.1 is ready")
        b.library.update(id); await b.library.settle()
        #expect(try b.on("iPhone")?.version == "1.1" && b.on("iPhone")?.installs == 2 && asked(b) == 1 && b.notices.isEmpty)

        // The last week, in which they are told even if they never look.
        b.clock.time += 20 * 86400; await b.hours(2)
        #expect(line(b, id).tone == .attention && line(b, id).detail?.contains("Manage Certificates") == true && asked(b) == 1 && b.notices == [.expiring(b.place(id, "iPhone"))])
    }

    @Test(arguments: [true, false]) func changesToANewerCertificate(byHand: Bool) async throws {
        let (b, id) = try await deployed(certificateLasting: 53)
        if !byHand { b.clock.time += 30 * 86400; await b.hours(2) }
        let old = try #require(try b.on("iPhone")).by
        try b.certificate("new", lasting: 365); try b.world(#"certificates=["cert", "new"]"#)
        if byHand { b.library.renew(b.place(id, "iPhone")); await b.library.settle() } else { await b.hours(1) }
        // The new profile holds both, the old one first.
        let sum = try b.sh("shasum '\(b.home.path)/pretend/new.der'").split(separator: " ")[0].uppercased()
        #expect(try b.on("iPhone")?.installs == 2 && b.on("iPhone")?.by == sum && old != sum)
        #expect(b.copy(id, "iPhone").until!.timeIntervalSince(Date()) > 300 * 86400 && b.says(id) == "Up to date")
        await b.hours(3)
        #expect(try b.on("iPhone")?.installs == 2 && asked(b) == 2)
    }

    @Test func theirOtherDevicesFollowAtOnce() async throws {
        let b = try Bench(certificateLasting: 20); try b.release("1.0"); try b.world("free=false", "days=365")
        let id = try await b.deploy()
        #expect(b.says(id).hasPrefix("Your signing certificate ends"))
        try b.certificate("new", lasting: 365); try b.world(#"certificates=["cert", "new"]"#)
        b.library.renew(b.place(id, "iPhone")); await b.library.settle(); await b.later(3)
        #expect(try b.on("iPhone")?.installs == 2 && b.on("iPad")?.installs == 2 && b.says(id) == "Up to date")
    }

    /// Someone who does nothing. Xcode replaces a certificate that is over, so that is when to be there.
    @Test func renewsRightAfterTheCertificateIsOver() async throws {
        let (b, id) = try await deployed(certificateLasting: 53)
        b.clock.time = b.copy(id, "iPhone").until!.addingTimeInterval(-2.5 * 3600); await b.later()
        #expect(asked(b) == 2 && b.copy(id, "iPhone").trouble?.kind == .renewalStuck && line(b, id).text == "Your signing certificate ends today" || line(b, id).text.hasSuffix("tomorrow"))
        await b.hours(2)
        #expect(asked(b) == 2)
        try b.world("certificates=[]"); await b.hours(1)
        #expect(try b.on("iPhone")?.installs == 2 && b.log.contains("made a new certificate") && b.copy(id, "iPhone").until! > b.clock.time)
        #expect(b.says(id) == "Up to date")
    }

    /// Saved by a version that didn't write down what ends.
    @Test(arguments: [true, false]) func readsWhatWasSavedBefore(hasProfile: Bool) async throws {
        let (b, id) = try await deployed(certificateLasting: 53)
        let file = b.library.folders.library, saved = try String(contentsOf: file, encoding: .utf8)
        #expect(saved.contains(#""ends" : "certificate""#))
        try saved.split(separator: "\n").filter { !$0.contains(#""ends""#) }.joined(separator: "\n").write(to: file, atomically: true, encoding: .utf8)
        if !hasProfile { for file in try FileManager.default.contentsOfDirectory(at: b.library.folders.profiles, includingPropertiesForKeys: nil) { try FileManager.default.removeItem(at: file) } }
        b.open()
        #expect(b.library.app(id)?.copies.first?.build?.title == "1.0" && b.library.app(id)?.copies.first?.ends == nil)
        await b.library.start(); await b.library.settle()
        #expect(b.copy(id, "iPhone").ends == (hasProfile ? .certificate : nil))
        #expect(line(b, id).detail?.hasSuffix("when your signing certificate ends") == hasProfile && line(b, id).detail?.hasPrefix("Signed until ") == true)
    }
}

/// A device in standby is still listed, but doesn't answer.
@MainActor @Suite struct WakingTests {
    @Test(.timeLimit(.minutes(1))) func goesOnWithinSecondsWhenTheDeviceWakes() async throws {
        let b = try Bench(); try b.release("1.0")
        let id = try await b.deploy(on: ["iPad"]), place = b.place(id, "iPad")
        try b.release("1.1"); await b.later(3700)
        b.library.patience = [4]
        try b.world("iPad.asleep=true")
        b.library.update(id); await b.library.settle()
        #expect(b.says(id) == "Pat’s iPad doesn’t answer" && b.library.canCancel(place) && b.notices.isEmpty)
        await b.later(3)
        #expect(b.log.components(separatedBy: "asked while asleep").count == 3)
        // It wakes while it's being asked, which that question doesn't notice.
        b.clock.time += 3; await b.library.tick()
        while b.log.components(separatedBy: "asked while asleep").count < 4 { try await Task.sleep(for: .milliseconds(20)) }
        #expect(b.says(id) == "Pat’s iPad doesn’t answer" && b.library.canCancel(place))
        try b.world("iPad.asleep=false"); await b.library.settle()
        #expect(try b.on("iPad")?.version == "1.0")
        await b.later(3)
        #expect(try b.on("iPad")?.version == "1.1" && b.on("iPad")?.installs == 2 && b.copy(id, "iPad").trouble == nil)
    }

    @Test func isLookedForEveryFewSecondsWhileSomeoneWaits() async throws {
        let b = try Bench(); try b.release("1.0")
        let id = try await b.deploy(on: ["iPad"])
        try b.release("1.1"); await b.later(3700)
        try b.world("iPad.near=false")
        b.library.update(id); await b.library.settle(); await b.later(3)
        #expect(b.says(id, "iPad") == "Gets 1.1 when it’s back" && b.library.line(for: b.copy(id, "iPad"), of: b.library.app(id)!).detail?.contains("wake it") == true)
        try b.world("iPad.near=true"); await b.later(3)
        #expect(try b.on("iPad")?.version == "1.1")
    }

    /// Nobody waits for an update that comes by itself, or ten minutes after a click. Then a device isn't asked every few seconds.
    @Test func isLeftAloneWhenNobodyWaits() async throws {
        let b = try Bench(); try b.release("1.0")
        let id = try await b.deploy(on: ["iPad"])
        b.library.set(policy: .install, for: id); await b.library.settle(); b.clock.time += 700
        try b.world("iPad.asleep=true", "stuck=0"); try b.release("1.1"); await b.library.check(); await b.library.settle()
        #expect(b.copy(id, "iPad").trouble?.kind == .away)
        let asked = b.log.components(separatedBy: "asked while asleep").count
        await b.later(3); await b.later(3)
        #expect(b.log.components(separatedBy: "asked while asleep").count == asked)
        try b.world("iPad.asleep=false"); await b.later(60)
        #expect(try b.on("iPad")?.version == "1.1")
    }
}

@MainActor @Suite struct NameTests {
    @Test func aPrereleaseGoesByItsOwnName() async throws {
        let b = try Bench(); try b.release("1.2.2")
        let id = try await b.deploy(on: ["iPhone"]); b.library.trustDone(id)
        func row() -> String { b.library.line(for: b.copy(id, "iPhone"), of: b.library.app(id)!).text }
        b.library.set(prereleases: true, for: id); await b.library.settle()
        try b.release("1.3.0", tag: "v1.3.0-beta.1", prerelease: true); await b.later(3700)
        #expect(b.says(id) == "1.3.0-beta.1 is ready" && row() == "Has 1.2.2" && b.library.updateMeans(b.library.app(id)!).hasPrefix("Installs 1.3.0-beta.1 on"))
        b.library.update(id); await b.library.settle()
        #expect(row() == "1.3.0-beta.1" && b.library.app(id)?.history.first?.text == "1.3.0-beta.1 installed on Pat’s iPhone Duo")
        // The next one has the same number inside, and is offered because its file is another.
        try b.release("1.3.0", tag: "v1.3.0-beta.2", prerelease: true); await b.later(3700)
        #expect(b.says(id) == "1.3.0-beta.2 is ready" && row() == "Has 1.3.0-beta.1")
        try b.world("iPhone.near=false"); await b.library.lookForDevices(); b.library.update(id); await b.library.settle()
        #expect(b.says(id) == "Pat’s iPhone Duo gets 1.3.0-beta.2 when it’s back")
        try b.world("iPhone.near=true"); await b.later(3)
        #expect(row() == "1.3.0-beta.2" && b.says(id) == "Up to date")
        try b.release("1.3.0"); await b.later(3700)
        #expect(b.says(id) == "1.3.0 is ready")
        b.library.update(id); await b.library.settle()
        #expect(try row() == "1.3.0" && b.on("iPhone")?.installs == 4)
    }

    @Test(arguments: [("v1.3.0-beta.1", true, "1.3.0-beta.1"), ("1.3.0-beta.1", true, "1.3.0-beta.1"), ("v1.3.0", false, "1.3.0"), ("v1.3.0", true, "1.3.0"), ("app-v1.3.0-rc2", true, "1.3.0-rc2"),
                      ("nightly", true, "1.3.0 (nightly)"), ("nightly", false, "1.3.0"), ("ios-1.3.0", false, "1.3.0"), ("build-11.3.0", true, "1.3.0 (build-11.3.0)"), (nil, false, "1.3.0")])
    func namesABuild(tag: String?, prerelease: Bool, name: String) {
        var build = Build(id: "x", file: "App.ipa", tag: tag, date: Date(), prerelease: prerelease)
        #expect(build.title != name || tag?.contains("1.3.0") == true)          // the tag alone, until the file is known
        build.facts = IPAFacts(bundleID: "com.example.app", name: "App", version: "1.3.0", number: "20")
        #expect(build.title == name)
    }
}
