import Foundation
import Testing
@testable import DuoLoaderCore

/// The places where a mistake could lose someone's data, put the wrong build on a device or connect somewhere it shouldn't.
@MainActor @Suite struct PromiseTests {
    @Test func deploysToBothAndUpdatesWithOneClick() async throws {
        let b = try Bench(); try b.release("1.0")
        let id = try await b.deploy()
        #expect(try b.on("iPhone")?.version == "1.0" && b.on("iPad")?.version == "1.0")
        #expect(b.says(id) == "Allow it once on Pat’s iPhone Duo and Pat’s iPad")
        b.library.trustDone(id)
        #expect(b.says(id) == "Up to date")
        let data = try b.on("iPhone")?.data
        try b.release("1.1")
        await b.later(3700)
        #expect(b.says(id) == "1.1 is ready" && b.notices.isEmpty)
        #expect(try b.on("iPhone")?.version == "1.0")
        b.library.update(id); await b.library.settle()
        #expect(try b.on("iPhone")?.version == "1.1" && b.on("iPad")?.version == "1.1" && b.on("iPhone")?.data == data)
        #expect(b.says(id) == "Up to date")
        #expect(b.log.components(separatedBy: "asked for a profile").count == 3)      // once for each device it had to register, none for the update
        let kept = try FileManager.default.contentsOfDirectory(atPath: b.library.folders.work.path)
        #expect(kept.filter { $0 != "Blank" }.isEmpty)
    }

    @Test func aDeviceThatWasAwayGetsOnlyTheNewestOnceEvenAfterQuitting() async throws {
        let b = try Bench(); try b.release("1.0")
        let id = try await b.deploy()
        try b.world("iPad.near=false"); try b.release("1.1")
        await b.later(3700)
        await b.library.lookForDevices()       // as opening the window or the menu bar panel does
        #expect(b.library.line(for: b.library.app(id)!).detail == "For Pat’s iPhone Duo now, and Pat’s iPad when it’s back")
        b.library.update(id); await b.library.settle()
        #expect(b.library.sentence(for: b.copy(id, "iPad"), of: b.library.app(id)!) == "Pat’s iPad gets 1.1 when it’s back")
        #expect(try b.on("iPhone")?.version == "1.1" && b.on("iPad")?.version == "1.0")
        #expect(b.says(id, "iPad") == "Gets 1.1 when it’s back")
        try b.release("1.2")
        await b.later(3700)
        #expect(b.says(id, "iPad") == "Gets 1.2 when it’s back")
        b.open(); await b.library.start(); await b.library.settle()
        #expect(b.says(id, "iPad") == "Gets 1.2 when it’s back")
        try b.world("iPad.near=true")
        await b.later(120)
        #expect(try b.on("iPad")?.version == "1.2" && b.on("iPad")?.installs == 2 && b.on("iPhone")?.version == "1.1")
        await b.later(120); await b.later(4000)
        #expect(try b.on("iPad")?.installs == 2)
    }

    @Test func checksTheDeviceWhenTheConnectionDrops() async throws {
        let b = try Bench(); try b.release("1.0")
        let id = try await b.deploy()
        try b.release("1.1"); await b.later(3700)
        // The iPhone vanishes before the app arrived, the iPad just after.
        try b.world("iPhone.vanish=before", "iPad.vanish=after")
        b.library.update(id); await b.library.settle()
        #expect(b.copy(id, "iPhone").build?.title == "1.0" && b.copy(id, "iPad").build?.title == "1.0")
        #expect(b.copy(id, "iPhone").want != nil && b.copy(id, "iPad").attempt != nil)
        b.open(); await b.library.start(); await b.library.settle()
        try b.world("iPhone.near=true", "iPad.near=true")
        await b.later(120)
        #expect(b.copy(id, "iPhone").build?.title == "1.1" && b.copy(id, "iPad").build?.title == "1.1")
        #expect(try b.on("iPhone")?.installs == 2 && b.on("iPad")?.installs == 2)      // the iPad wasn't given it a second time
    }

    @Test func renewsWithoutANewVersion() async throws {
        let b = try Bench(); try b.release("1.0"); try b.world("used=5")
        let id = try await b.deploy(on: ["iPhone"])
        let before = try #require(try b.on("iPhone"))
        await b.later(1000)
        let after = try #require(try b.on("iPhone"))
        #expect(after.version == "1.0" && after.until > before.until && after.data == before.data && after.installs == 2)
        await b.later(1000)
        #expect(try b.on("iPhone")?.installs == 2)
        #expect(b.notices.isEmpty && b.library.app(id)?.history.first?.text.hasPrefix("Renewed") == true)
    }

    @Test func aRenewalThatNeedsAPersonSaysWhatToDo() async throws {
        let b = try Bench(); try b.release("1.0"); try b.world("used=5")
        let id = try await b.deploy(on: ["iPhone"])
        try b.world("account=out")
        await b.later(1000)
        #expect(b.says(id) == "Sign in to Xcode again" && b.notices == [.needsPerson(b.place(id, "iPhone"))])
        // The profile it had was put back where Xcode keeps it.
        #expect(try FileManager.default.contentsOfDirectory(atPath: b.home.appendingPathComponent("Library/Developer/Xcode/UserData/Provisioning Profiles").path).count == 1)
        try b.world("account=in")
        b.library.tryAgain(b.place(id, "iPhone")); await b.library.settle()
        #expect(try b.on("iPhone")?.installs == 2)
    }

    /// A newer build that can't go on, for whatever reason, is no reason to let the one that's there run out.
    @Test(arguments: [true, false]) func aStuckUpdateDoesNotStopRenewing(byItself: Bool) async throws {
        let b = try Bench(); try b.release("1.0"); try b.world("used=5")
        let id = try await b.deploy(on: ["iPhone"])
        let until = try #require(b.copy(id, "iPhone").until)
        if byItself { b.library.set(policy: .install, for: id) }
        try b.release("1.1", minimum: "99.0"); await b.library.check(); b.library.update(id); await b.library.settle()
        #expect(b.copy(id, "iPhone").trouble?.kind == .needsNewerSystem)
        await b.hours(60)
        #expect(try b.on("iPhone")?.version == "1.0" && b.on("iPhone")?.installs == 2)
        #expect(b.copy(id, "iPhone").until! > until && b.copy(id, "iPhone").until! > b.clock.time)
        // The update is still there, with its reason, and they were told about it once.
        #expect(b.copy(id, "iPhone").want?.build.title == "1.1" && b.says(id) == "Needs a newer iOS" && b.notices == [.needsPerson(b.place(id, "iPhone"))])
    }

    @Test func aFileThatCannotBeFetchedDoesNotStopRenewing() async throws {
        let b = try Bench(); try b.release("1.0"); try b.world("used=5")
        let id = try await b.deploy(on: ["iPhone"])
        b.library.set(policy: .tell, for: id)
        try b.release("1.1"); await b.library.check()
        b.github.isUnplugged = true
        b.library.update(id); await b.hours(60)
        #expect(try b.on("iPhone")?.version == "1.0" && b.on("iPhone")?.installs == 2 && b.copy(id, "iPhone").until! > b.clock.time)
        b.github.isUnplugged = false; await b.hours(2)
        #expect(try b.on("iPhone")?.version == "1.1")
    }

    /// Xcode may keep handing back the old signature. Then neither the renewal nor a stuck update may be tried over and over.
    @Test(.timeLimit(.minutes(1))) func aStuckUpdateAndAStuckRenewalDoNotChaseEachOther() async throws {
        let b = try Bench(); try b.release("1.0"); try b.world("used=5", "again=999")
        let id = try await b.deploy(on: ["iPhone"])
        try b.release("1.1", minimum: "99.0"); await b.library.check(); b.library.update(id)
        await b.hours(13)
        let asked = b.log.components(separatedBy: "asked for a profile").count - 1
        #expect(asked >= 3 && asked <= 5, "\(asked) times")             // the first install, and then every six hours
        #expect(b.copy(id, "iPhone").want?.build.title == "1.1" && b.says(id) == "Needs a newer iOS")
        try b.world("again=0", "used=0"); await b.hours(8)
        #expect(try b.on("iPhone")?.version == "1.0" && b.on("iPhone")?.installs == 2)
    }

    /// What fails after it was cancelled is nobody's trouble, and mustn't stand in the way of the next renewal.
    @Test(.timeLimit(.minutes(1))) func cancellingWhileSigningLeavesNoTroubleBehind() async throws {
        let b = try Bench(); try b.release("1.0"); try b.world("used=5")
        let id = try await b.deploy(on: ["iPhone"]), place = b.place(id, "iPhone")
        try b.world("account=out")
        b.library.renew(place)
        while b.library.activity[place] != .signing { try await Task.sleep(for: .milliseconds(1)) }
        b.library.cancel(place)
        #expect(b.copy(id, "iPhone").want == nil)
        await b.library.settle()
        #expect(b.copy(id, "iPhone").trouble == nil && b.notices.isEmpty)
        try b.world("account=in"); await b.hours(26)
        #expect(try b.on("iPhone")?.installs == 2)
    }

    @Test func whoeverRenewsByHandCanAlsoDoItDuringAStuckUpdate() async throws {
        let b = try Bench(); try b.release("1.0"); try b.world("used=5")
        let id = try await b.deploy(on: ["iPhone"]); b.library.trustDone(id)
        b.library.change { $0.renewal = .remind }
        try b.release("1.1", minimum: "99.0"); await b.library.check(); b.library.update(id); await b.hours(20)
        #expect(try b.on("iPhone")?.installs == 1 && b.notices.contains(.expiring(b.place(id, "iPhone"))))
        #expect(b.library.line(for: b.library.app(id)!).actions.first == .renew)
        b.library.renew(b.place(id, "iPhone")); await b.library.settle()
        #expect(try b.on("iPhone")?.installs == 2 && b.copy(id, "iPhone").want?.build.title == "1.1")
    }

    @Test func noticesWhatWasPutRightOnTheDevice() async throws {
        let b = try Bench(); try b.release("1.0"); try b.world("used=5")
        let id = try await b.deploy(on: ["iPhone"])
        try b.world("iPhone.developer=false"); await b.library.lookForDevices(); await b.later(1000)
        #expect(b.copy(id, "iPhone").trouble?.kind == .developerModeOff)
        try b.world("iPhone.developer=true"); await b.hours(2)
        #expect(try b.on("iPhone")?.installs == 2 && b.copy(id, "iPhone").trouble == nil)

        b.library.set(policy: .install, for: id)
        try b.release("1.1", minimum: "27.5"); await b.hours(2)
        #expect(b.copy(id, "iPhone").trouble?.kind == .needsNewerSystem)
        try b.world("iPhone.system=\"27.5\""); await b.hours(2)
        #expect(try b.on("iPhone")?.version == "1.1")
    }

    @Test func aThirdPlaceThatComesFreeIsTaken() async throws {
        let b = try Bench(); try b.release("1.0"); try b.world("iPhone.others=3")
        let id = try await b.deploy(on: ["iPhone"])
        #expect(b.copy(id, "iPhone").trouble?.kind == .tooManyApps)
        try b.world("iPhone.others=2"); await b.hours(2)
        #expect(try b.on("iPhone")?.version == "1.0" && b.notices.count == 1)
    }

    @Test func aLockedMacIsNotMistakenForBeingSignedOut() async throws {
        let b = try Bench(); try b.release("1.0"); try b.world("used=5")
        let id = try await b.deploy(on: ["iPhone"])
        try b.world("macLocked=true")
        await b.later(1000)
        #expect(b.copy(id, "iPhone").trouble?.kind == .macLocked && b.notices.isEmpty)
        try b.world("macLocked=false"); b.library.wake()
        await b.later()
        #expect(try b.on("iPhone")?.installs == 2)
    }

    @Test func neverErasesUnlessToldTo() async throws {
        let b = try Bench(); try b.release("1.0")
        let id = try await b.deploy()
        let data = try b.on("iPhone")?.data
        try b.release("1.1"); await b.later(3700)
        try b.world("team=NEWTEAM999")
        b.open(); await b.library.start()
        b.library.updateAll(); await b.library.settle()
        #expect(b.copy(id, "iPhone").trouble?.kind == .wouldErase && b.copy(id, "iPad").trouble?.kind == .wouldErase)
        #expect(try b.on("iPhone")?.version == "1.0" && b.on("iPhone")?.data == data)
        b.library.declineErasing(b.place(id, "iPhone"))
        #expect(b.says(id, "iPhone") == "Stays at 1.0")
        // Neither another build, nor time, nor Update All goes against that.
        try b.release("1.2"); b.library.set(policy: .install, for: id); await b.later(3700); b.library.updateAll(); await b.later(90000)
        #expect(try b.on("iPhone")?.data == data && b.on("iPad")?.version == "1.0" && !b.log.contains("ERASED"))
        // A yes counts for that device alone.
        await b.library.lookForDevices(); await b.library.settle()
        b.library.allowErasing(b.place(id, "iPhone")); await b.library.settle()
        #expect(try b.on("iPhone")?.version == "1.2" && b.on("iPhone")?.data != data && b.on("iPad")?.version == "1.0")
        #expect(b.log.components(separatedBy: "ERASED").count == 2)
    }

    @Test func theRightAccountMakesARefusalPointless() async throws {
        let b = try Bench(); try b.release("1.0")
        let id = try await b.deploy(on: ["iPhone"])
        try b.release("1.1"); await b.later(3700); try b.world("team=NEWTEAM999")
        b.library.update(id); await b.library.settle(); b.library.declineErasing(b.place(id, "iPhone"))
        try b.world("team=TEAM123456"); b.open(); await b.library.start()
        #expect(b.says(id) == "1.1 is ready")
    }

    @Test func aSurpriseMismatchFoundByTheDeviceAlsoAsks() async throws {
        let b = try Bench(); try b.release("1.0"); try b.world("team=OLDTEAM111")
        let old = try await b.deploy(on: ["iPhone"])
        b.library.forget(old)                              // DuoLoader no longer knows who signed it
        try b.world("team=NEWTEAM999"); b.open()
        let id = try await b.deploy(on: ["iPhone"])
        #expect(b.copy(id, "iPhone").trouble?.kind == .wouldErase && !b.log.contains("ERASED"))
    }

    @Test func asksBeforeReplacingACopyWhoseSharedDataCouldGo() async throws {
        let b = try Bench(); try b.release("1.0", code: "group.com.example.shared")
        // Someone put it on the iPhone with Xcode. The iPad doesn't have it.
        try b.world(#"iPhone.apps={"com.example.app":{"bundleIdentifier":"com.example.app","name":"Sample","version":"0.9","bundleVersion":"1","url":"x","signedAs":"TEAM123456.com.example.app","data":"mine","installs":1,"until":"","icon":[]}}"#)
        let id = try await b.deploy()
        #expect(b.copy(id, "iPhone").trouble?.kind == .mightLose && b.copy(id, "iPhone").trouble?.about == "group.com.example.shared")
        #expect(try b.on("iPhone")?.version == "0.9" && b.on("iPad")?.version == "1.0")
        b.library.replaceAnyway(b.place(id, "iPhone")); await b.library.settle()
        try b.release("1.1", code: "group.com.example.shared"); await b.later(3700); b.library.update(id); await b.library.settle()
        #expect(try b.on("iPhone")?.version == "1.1" && b.on("iPhone")?.data == "mine")      // asked once, not for every update
    }

    @Test func aPermissionToEraseDoesNotWaitForADevice() async throws {
        let b = try Bench(); try b.release("1.0")
        let id = try await b.deploy(on: ["iPhone"])
        try b.release("1.1"); await b.later(3700); try b.world("team=NEWTEAM999"); b.open(); await b.library.start()
        b.library.update(id); await b.library.settle()
        try b.world("iPhone.near=false"); b.library.allowErasing(b.place(id, "iPhone")); await b.library.settle()
        try b.world("iPhone.near=true"); await b.later(200); await b.later(4000)
        #expect(!b.log.contains("ERASED") && b.copy(id, "iPhone").trouble?.kind == .wouldErase)
    }

    @Test func anotherAppInTheSameRepositoryIsRefused() async throws {
        let b = try Bench(); try b.release("1.0")
        let id = try await b.deploy(on: ["iPhone"])
        b.library.set(policy: .install, for: id)
        try b.release("2.0", bundle: "com.example.other"); await b.later(3700)
        #expect(b.library.app(id)?.trouble?.kind == .differentProduct)
        #expect(try b.on("iPhone")?.version == "1.0" && b.on("iPhone", "com.example.other") == nil)
        b.library.skip(id); await b.later(3700)
        #expect(b.library.app(id)?.trouble == nil && b.library.app(id)?.latest.title == "1.0")
    }

    /// A link in an IPA mustn't make DuoLoader write anywhere but in its own copy.
    @Test func linksThatLeadOutsideAreRefusedAndOthersKept() async throws {
        let b = try Bench(); await b.library.start()
        let outside = b.home.appendingPathComponent("outside"), folder = b.home.appendingPathComponent("linked"), app = folder.appendingPathComponent("Payload/Sample.app")
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true); try Data("mine".utf8).write(to: outside.appendingPathComponent("file"))
        /// Unpacks a good IPA, changes it, and packs it with its links.
        func linked(_ change: String) throws -> URL {
            try b.ipa("1.0").write(to: b.home.appendingPathComponent("good.ipa"))
            try b.sh("rm -rf '\(folder.path)' && mkdir '\(folder.path)' && cd '\(folder.path)' && unzip -q ../good.ipa && cd Payload/Sample.app && O='\(outside.path)' && \(change) && cd '\(folder.path)' && zip -qry out.ipa Payload")
            return folder.appendingPathComponent("out.ipa")
        }
        for change in ["ln -s \"$O/file\" DuoLoaderIcon60x60@2x.png", "ln -s \"$O\" en.lproj", "ln -s ../../../outside/file x", "ln -s ../../elsewhere x", "ln -s . a && ln -s a/../../.. b",
                       "mv Info.plist ../../i && ln -s ../../i Info.plist", "cd .. && mv Sample.app ../Real.app && ln -s ../Real.app Sample.app && cd ../Real.app"] {
            let draft = Draft(library: b.library); await draft.open(try linked(change))
            #expect(draft.build?.facts == nil && draft.trouble?.kind == .damaged && draft.trouble?.technical?.contains("a link that leads outside") == true, "\(change)")
            draft.close()
        }
        // One name twice, first as a link and then as a folder on the other side of it.
        try b.sh("cd '\(b.home.path)' && python3 -c \"import zipfile, shutil; shutil.copy('good.ipa', 'through.ipa'); z = zipfile.ZipFile('through.ipa', 'a'); i = zipfile.ZipInfo('Payload/Sample.app/In'); i.create_system = 3; i.external_attr = 0o120777 << 16; z.writestr(i, 'Sample'); z.writestr('Payload/Sample.app/in/file', 'x'); z.close()\"")
        let through = Draft(library: b.library); await through.open(b.home.appendingPathComponent("through.ipa")); #expect(through.trouble?.technical?.contains("a link that leads outside") == true); through.close()

        let good = Draft(library: b.library); await good.open(try linked("mkdir -p Extras/deep && echo hi > Extras/text && ln -s Extras/text link && ln -s ../../link Extras/deep/back"))
        let id = try #require(await good.finish()); good.close(); await b.library.settle()
        #expect(try b.on("iPhone")?.version == "1.0" && b.copy(id, "iPhone").trouble == nil)
        #expect(try String(contentsOf: outside.appendingPathComponent("file"), encoding: .utf8) == "mine" && FileManager.default.contentsOfDirectory(atPath: outside.path) == ["file"])
        // And the look at what was really unpacked agrees.
        #expect(IPAReader.linksStayInside(unpacked: app))
        try b.sh("ln -s '\(outside.path)' '\(app.path)/out'"); #expect(!IPAReader.linksStayInside(unpacked: app))
    }

    @Test func whatTheyDeletedIsNotPutBack() async throws {
        let b = try Bench(); try b.release("1.0")
        let id = try await b.deploy(on: ["iPhone"])
        b.library.set(policy: .install, for: id)
        try b.world("iPhone.apps={}"); try b.release("1.1"); await b.later(3700)
        #expect(try b.on("iPhone") == nil && b.copy(id, "iPhone").trouble?.kind == .removed)
        b.library.install(b.place(id, "iPhone")); await b.library.settle()
        #expect(try b.on("iPhone")?.version == "1.1")
    }

    @Test func lockedFullAndCancelled() async throws {
        let b = try Bench(); try b.release("1.0"); try b.world("iPhone.locked=true", "iPad.others=3")
        let id = try await b.deploy()
        #expect(b.says(id, "iPhone") == "Unlock Pat’s iPhone Duo" && b.copy(id, "iPad").trouble?.kind == .tooManyApps)
        try b.world("iPhone.locked=false"); await b.later(30)
        #expect(try b.on("iPhone")?.version == "1.0" && b.on("iPad") == nil)
        b.library.cancel(b.place(id, "iPad")); try b.world("iPad.others=0"); await b.later(4000)
        #expect(try b.on("iPad") == nil)
    }

    @Test func aNameAndIconSurviveAndCanBeUndone() async throws {
        let b = try Bench(); try b.release("1.0")
        let id = try await b.deploy(on: ["iPhone"])
        try Data("picture".utf8).write(to: b.library.folders.icon("mine.png"))
        b.library.set(look: Look(name: "My App", icon: "mine.png"), for: id); await b.library.settle()
        #expect(try b.on("iPhone")?.name == "My App" && b.on("iPhone")?.icon.isEmpty == false && b.on("iPhone")?.version == "1.0")
        try b.release("1.1"); await b.later(3700); b.library.update(id); await b.library.settle()
        #expect(try b.on("iPhone")?.name == "My App" && b.on("iPhone")?.version == "1.1")
        b.library.set(look: .original, for: id); await b.library.settle()
        #expect(try b.on("iPhone")?.name == "Sample" && b.on("iPhone")?.icon == [])
    }

    @Test func aLocalFileIsLeftAloneAndItsFolderIsWatched() async throws {
        let b = try Bench(); let folder = b.home.appendingPathComponent("My Builds"); try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent("Sample-1.0.ipa"), data = try b.ipa("1.0"); try data.write(to: file)
        await b.library.start()
        let draft = Draft(library: b.library); await draft.open(file)
        let id = try #require(await draft.finish()); draft.close(); await b.library.settle()
        #expect(try b.on("iPhone")?.version == "1.0" && Data(contentsOf: file) == data)
        try await Task.sleep(for: .seconds(0.1))
        try b.ipa("1.1").write(to: folder.appendingPathComponent("Sample-1.1.ipa")); try b.ipa("9.0", bundle: "com.example.other").write(to: folder.appendingPathComponent("Other-9.0.ipa"))
        await b.later(20); await b.later(20)
        #expect(b.says(id) == "1.1 is ready" && b.github.asked == 0)
        b.library.update(id); await b.library.settle()
        #expect(try b.on("iPad")?.version == "1.1")
    }

    @Test func prereleasesOnlyWhenChosenAndNeverBackwards() async throws {
        let b = try Bench(); try b.release("2.0")
        let id = try await b.deploy(on: ["iPhone"])
        try b.release("2.1", prerelease: true); try b.release("1.9.5"); await b.later(3700)
        #expect(b.library.app(id)?.latest.title == "2.0")
        b.library.set(prereleases: true, for: id); await b.library.settle()
        #expect(b.library.app(id)?.latest.title == "2.1")
        b.library.set(prereleases: false, for: id); await b.library.settle()
        #expect(b.library.app(id)?.latest.title == "2.0")
    }
}

@Suite struct SmallTests {
    private func build(_ file: String, _ tag: String) -> Build { Build(id: file + tag, file: file, tag: tag, date: Date(timeIntervalSince1970: 0)) }

    @Test func remembersWhichFileTheyMeant() {
        func pick(_ files: [String], _ tag: String, chosen: String, _ chosenTag: String) -> Choosing.Answer { Choosing.pick(from: files.map { build($0, tag) }, chosen: chosen, chosenTag: chosenTag, wasOnly: files.count == 1) }
        #expect(pick(["PPSSPP-iOS-v2.0.3.ipa"], "v2.0.3", chosen: "PPSSPP-iOS-v2.0.2.ipa", "v2.0.2") == .one(build("PPSSPP-iOS-v2.0.3.ipa", "v2.0.3")))
        #expect(pick(["UTM-HV.ipa", "UTM-SE.ipa", "UTM.ipa"], "v5.1", chosen: "UTM-SE.ipa", "v5.0") == .one(build("UTM-SE.ipa", "v5.1")))
        #expect(pick(["App-9f8e7d6.ipa", "App-debug-9f8e7d6.ipa"], "nightly", chosen: "App-1a2b3c4.ipa", "nightly") == .one(build("App-9f8e7d6.ipa", "nightly")))
        #expect(pick(["App-15.ipa", "Kiosk-15.ipa"], "b15", chosen: "App-14.ipa", "b14") == .one(build("App-15.ipa", "b15")))
        if case .ask(let files) = pick(["New-A.ipa", "New-B.ipa"], "v3", chosen: "Old.ipa", "v2") { #expect(files.count == 2) } else { Issue.record("should ask") }
    }

    @Test func leavesOutFilesForOtherDevices() {
        #expect(["UTM.ipa", "UTM-SE.ipa", "App-iOS.IPA"].allSatisfy(GitHub.isForDevices) && !["UTM-visionOS.ipa", "App-tvOS.ipa", "App.zip"].contains(where: GitHub.isForDevices))
    }

    @Test func connectsOnlyToGitHub() {
        for good in ["https://api.github.com/repos/a/b", "https://release-assets.githubusercontent.com/x?y=1", "https://objects.githubusercontent.com/x"] { #expect(GitHub.mayVisit(URL(string: good))) }
        for bad in ["http://github.com/a", "https://github.com.evil.example/a", "https://evil.example/github.com", "https://raw.githubusercontent.com/a", "https://user@github.com/a", "https://github.com:8443/a", "file:///etc/passwd"] { #expect(!GitHub.mayVisit(URL(string: bad)), "\(bad)") }
    }

    /// Follows GitHub's real redirect to a small text file. Only run where asked, by tools/ask.sh.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["DUOLOADER_REAL_GITHUB"] != nil)) func realGitHub() async throws {
        let transport = GitHubOnly(), file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        try await transport.download(URL(string: "https://github.com/cli/cli/releases/download/v2.60.0/gh_2.60.0_checksums.txt")!, to: file) { _ in }
        #expect(try String(contentsOf: file, encoding: .utf8).contains("gh_2.60.0_macOS"))
        await #expect(throws: Trouble.self) { _ = try await transport.get(URL(string: "https://example.com/")!) }
        print("real: followed a download to GitHub's own file host")
        do {
            let releases = try await GitHub(transport: transport).releases(owner: "utmapp", name: "UTM")
            #expect(releases.contains { $0.files.count > 1 && $0.files.allSatisfy { GitHub.mayVisit($0.download) } })
            print("real: \(releases.count) releases, newest \(releases.first?.tag ?? "none")")
        } catch let trouble as Trouble where trouble.kind == .githubBusy { print("real: GitHub's hourly limit for this address is used up, until \(trouble.about ?? "?")") }
    }

    @Test func understandsWhatPeoplePaste() {
        for text in ["https://github.com/pat/app", "github.com/pat/app/releases/tag/v1", "pat/app", " git@github.com:pat/app.git ", "https://www.github.com/pat/app?tab=readme", "https://github.com/pat/app/"] {
            let found = GitHub.repository(in: text); #expect(found?.owner == "pat" && found?.name == "app", "\(text)")
        }
        for text in ["", "pat", "https://gitlab.com/pat/app", "https://github.com/pat", "example.com/app", "pat/../x", "github.community/pat/app"] { #expect(GitHub.repository(in: text) == nil, "\(text)") }
    }

    @Test func keepsPrivateThingsOutOfWhatItShows() {
        let said = Trouble.withoutPrivateDetails("error: No Account for Team \"Pat Example\" pat@example.com 00008150-001122334455667A 11111111-2222-3333-4444-555555555555 /Users/pat/Library Apple Development: Pat Example (ABCDE12345)\nTEAM123456 failed")
        for secret in ["Pat", "pat", "0000815", "11111111", "TEAM123456", "ABCDE"] { #expect(!said.contains(secret), "\(secret) in \(said)") }
    }

    /// The first is what a real Mac said. The others are from Apple's documentation and other people's reports.
    @Test func knowsWhatAppleSays() {
        func xcode(_ said: String, locked: Bool = false) -> Trouble.Kind { Trouble.fromXcode(said, macLocked: locked).kind }
        let none = "error: No Accounts: Add a new account in Accounts settings.\nerror: No profiles for 'com.example.x' were found: Xcode couldn't find any iOS App Development provisioning profiles"
        #expect(xcode(none) == .signedOut && xcode(none, locked: true) == .macLocked)
        #expect(xcode("xcodebuild: error: Unable to find a destination matching the provided destination specifier:\n\t\t{ platform:iOS, id:x }") == .away)
        #expect(xcode("error: Your account has reached the maximum App ID limit. You may create up to 10 App IDs every 7 days.") == .tooManyAppIDs)
        let push = Trouble.fromXcode("error: Personal development teams, including \"Pat\", do not support the Push Notifications capability.", macLocked: false)
        #expect(push.kind == .capability && push.about == "Push Notifications" && xcode("gave up after 300 seconds") == .keychain)
        for (said, kind) in [("The specified device was not found. (Name: x)", Trouble.Kind.away), ("The operation failed since the device is locked.", .locked), ("The operation failed since Developer Mode is turned off on the device.", .developerModeOff),
                             ("This device has reached the maximum number of installed apps using a free developer profile", .tooManyApps), ("Upgrade's application-identifier entitlement string (A.x) does not match installed application's", .wouldErase)] {
            #expect(Trouble.fromDevice(said).kind == kind, "\(said)")
        }
    }

    @Test func rewritesRightsForAnotherTeam() {
        let rights = Signer.rights(from: ["application-identifier": "OLDTEAM111.com.a", "com.apple.developer.team-identifier": "OLDTEAM111", "get-task-allow": false, "keychain-access-groups": ["OLDTEAM111.com.a", "OLDTEAM111.shared"], "com.apple.security.application-groups": ["group.a"]])
        #expect(rights?["keychain-access-groups"] as? [String] == ["$(AppIdentifierPrefix)com.a", "$(AppIdentifierPrefix)shared"] && rights?.count == 2)
        #expect(Signer.rights(from: ["application-identifier": "OLDTEAM111.com.a", "keychain-access-groups": ["OLDTEAM111.com.a"]]) == nil)
        #expect(Signer.openSSLDate("notAfter=Dec 25 01:02:03 2027 GMT\n") != nil && isVersion("18.4", below: "18.10") && !isVersion("27", below: "26.4"))
        #expect(!IPAReader.staysInside(["Payload/../../x"]) && !IPAReader.staysInside(["/etc/x"]) && IPAReader.staysInside(["Payload/a..b/x"]))
    }

    /// A click on one app's button asks about that app, and leaves the hourly look for all as it was.
    @MainActor @Test func looksForOneAppOrForAll() async throws {
        let b = try Bench(); try b.release("1.0"); let id = try await b.deploy(on: ["iPhone"])
        #expect(b.library.app(id)?.checked == b.clock.time)
        await b.later(1); let all = b.library.lastCheck, asked = b.github.asked
        b.clock.time += 600; try b.release("1.1")
        await b.library.check(id)
        #expect(b.library.app(id)?.latest.facts?.version ?? b.library.app(id)?.latest.title == "1.1" && b.library.app(id)?.checked == b.clock.time && b.library.lastCheck == all && b.github.asked == asked + 1)

        // Two clicks at once, on different buttons: both are answered.
        b.clock.time += 60; let library = b.library!
        async let one: Void = library.check(id); async let every: Void = library.check(); _ = await (one, every)
        #expect(b.github.asked == asked + 3 && b.library.lastCheck == b.clock.time)

        // No answer: it says why, keeps the time of the last answer, and tries again within minutes.
        let last = b.clock.time; b.clock.time += 60; b.github.status = 500
        await b.library.check(id)
        #expect(b.library.checkTrouble?.kind == .offline && b.library.app(id)?.checked == last)
        b.github.status = 200; await b.later(301)
        #expect(b.library.checkTrouble == nil && b.library.app(id)?.checked == b.clock.time)
    }
}
