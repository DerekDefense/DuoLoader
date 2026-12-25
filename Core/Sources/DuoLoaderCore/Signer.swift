import Foundation

/// Permission from Apple to run one app on certain devices for a while.
struct Profile: Sendable {
    var uuid: String
    var appID: String
    var team: String
    var issued: Date
    var until: Date
    var devices: [String]
    var everyDevice: Bool
    var certificates: [Data]

    /// A profile is a signed envelope with a property list in plain sight inside.
    init?(_ data: Data) {
        guard let start = data.range(of: Data("<?xml".utf8)), let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex),
              let list = try? PropertyListSerialization.propertyList(from: data[start.lowerBound..<end.upperBound], format: nil) as? [String: Any],
              let uuid = list["UUID"] as? String, let until = list["ExpirationDate"] as? Date else { return nil }
        self.uuid = uuid; self.until = until
        issued = list["CreationDate"] as? Date ?? until.addingTimeInterval(-7 * 86400)
        appID = (list["Entitlements"] as? [String: Any])?["application-identifier"] as? String ?? ""
        team = (list["TeamIdentifier"] as? [String])?.first ?? appID.split(separator: ".").first.map(String.init) ?? ""
        devices = list["ProvisionedDevices"] as? [String] ?? []
        everyDevice = list["ProvisionsAllDevices"] as? Bool ?? false
        certificates = list["DeveloperCertificates"] as? [Data] ?? []
    }
    func covers(_ device: Device) -> Bool { everyDevice || devices.contains(device.udid) }
}

struct Signed: Sendable {
    var app: URL
    var until: Date
    var issued: Date
    var team: String
}

/// Changes and signs a copy of an IPA, with Xcode and `codesign` doing everything that involves the Apple account or its keys.
struct Signer: Sendable {
    let tools: Toolbox
    let folders: Folders
    /// Where Xcode keeps profiles.
    let xcodeProfiles: [URL]
    let macLocked: @Sendable () async -> Bool
    let now: @Sendable () -> Date

    init(tools: Toolbox, folders: Folders, macLocked: @escaping @Sendable () async -> Bool, now: @escaping @Sendable () -> Date) {
        self.tools = tools; self.folders = folders; self.macLocked = macLocked; self.now = now
        let user = URL(fileURLWithPath: tools.environment["HOME"] ?? NSHomeDirectory())
        xcodeProfiles = ["Library/Developer/Xcode/UserData/Provisioning Profiles", "Library/MobileDevice/Provisioning Profiles"].map { user.appendingPathComponent($0) }
    }

    // MARK: Accounts

    /// The teams of the accounts signed in to Xcode. Only their names and numbers are read.
    func teams() async -> [Team] {
        let settings = await tools.run("defaults", "export", "com.apple.dt.Xcode", "-", limit: 20)
        var found: [Team] = []
        if let all = try? PropertyListSerialization.propertyList(from: settings.out, format: nil) as? [String: Any] {
            for (key, value) in all.sorted(by: { $0.key < $1.key }) where key.hasPrefix("IDEProvisioningTeam") {
                for list in (value as? [String: Any] ?? [:]).sorted(by: { $0.key < $1.key }).map(\.value) {
                    for team in list as? [[String: Any]] ?? [] {
                        guard let id = team["teamID"] as? String, !found.contains(where: { $0.id == id }) else { continue }
                        found.append(Team(id: id, name: team["teamName"] as? String ?? id, free: team["isFreeProvisioningTeam"] as? Bool ?? (team["isFreeProvisioningTeam"] as? Int).map { $0 != 0 }))
                    }
                }
            }
        }
        if !found.isEmpty { return found }
        // Xcode may keep this elsewhere one day. Certificates name their team as well.
        let certificates = await tools.run("security", "find-certificate", "-a", "-c", "Apple Development", "-p", limit: 20).text
        for part in certificates.components(separatedBy: "-----BEGIN CERTIFICATE-----").dropFirst() {
            let file = folders.work.appendingPathComponent("\(UUID().uuidString).pem")
            defer { try? FileManager.default.removeItem(at: file) }
            try? Data(("-----BEGIN CERTIFICATE-----" + part).utf8).write(to: file)
            let subject = await tools.run("openssl", "x509", "-noout", "-subject", "-in", file.path, limit: 20).text
            guard let match = subject.range(of: #"OU ?= ?[A-Z0-9]{10}"#, options: .regularExpression) else { continue }
            let id = String(subject[match].suffix(10))
            if !found.contains(where: { $0.id == id }) { found.append(Team(id: id, name: "Team \(id)", free: nil)) }
        }
        return found
    }

    // MARK: Profiles

    private struct Rights {
        /// Entitlements to ask for, or nil for the plain ones.
        var wanted: [String: Any]?
        var stamp: String {
            guard let wanted, let data = try? PropertyListSerialization.data(fromPropertyList: wanted, format: .xml, options: 0) else { return "plain" }
            return String(data.reduce(UInt64(5381)) { ($0 &* 33) ^ UInt64($1) }, radix: 36)
        }
    }

    private struct Pass { var profile: Profile; var file: URL; var rights: URL; var identity: String; var until: Date }

    private func identity(for profile: Profile) async -> (sha: String, until: Date?)? {
        let listed = await tools.run("security", "find-identity", "-v", "-p", "codesigning", limit: 30).text
        for certificate in profile.certificates {
            let file = folders.work.appendingPathComponent("\(UUID().uuidString).cer")
            defer { try? FileManager.default.removeItem(at: file) }
            try? certificate.write(to: file)
            let sum = await tools.run("shasum", file.path, limit: 20)
            guard let sha = sum.text.split(separator: " ").first?.uppercased(), sha.count == 40, listed.uppercased().contains(sha) else { continue }
            let ends = await tools.run("openssl", "x509", "-inform", "der", "-noout", "-enddate", "-in", file.path, limit: 20).text
            return (sha, Self.openSSLDate(ends))
        }
        return nil
    }

    static func openSSLDate(_ text: String) -> Date? {
        guard let mark = text.range(of: "notAfter=") else { return nil }
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX"); format.timeZone = TimeZone(identifier: "GMT"); format.dateFormat = "MMM d HH:mm:ss yyyy zzz"
        let words = text[mark.upperBound...].split(whereSeparator: { $0 == " " || $0 == "\n" }).prefix(5).joined(separator: " ")
        return format.date(from: words)
    }

    /// The profile from last time, when it still does. This is what makes a second update quick, and possible with the Mac locked or offline.
    private func kept(_ bundleID: String, _ team: String, _ rights: Rights) async -> Pass? {
        let base = folders.profiles.appendingPathComponent(Folders.safe("\(team)-\(bundleID)-\(rights.stamp)"))
        let file = base.appendingPathExtension("mobileprovision"), rightsFile = base.appendingPathExtension("plist")
        guard let data = try? Data(contentsOf: file), let profile = Profile(data), profile.until > now(), FileManager.default.fileExists(atPath: rightsFile.path),
              let who = await identity(for: profile) else { return nil }
        return Pass(profile: profile, file: file, rights: rightsFile, identity: who.sha, until: min(profile.until, who.until ?? profile.until))
    }

    private func pass(_ bundleID: String, _ team: String, _ rights: Rights, for device: Device, lasting: Date, atLeast: Date) async throws -> Pass {
        let old = await kept(bundleID, team, rights)
        if let old, old.profile.covers(device), old.until > lasting { return old }
        do {
            var fresh = try await fetch(bundleID, team, rights, for: old?.profile.covers(device) == true ? nil : device, replacing: old)
            if !fresh.profile.covers(device) { fresh = try await fetch(bundleID, team, rights, for: device, replacing: nil) }
            guard fresh.profile.covers(device) else { throw Trouble(.unknown, technical: "error: Xcode's profile doesn't include this device") }
            return fresh
        } catch {
            // An update shouldn't fail because signing couldn't be renewed at the same time.
            if let old, old.profile.covers(device), old.until > atLeast { return old }
            throw error
        }
    }

    /// Has Xcode build an empty app with this identifier, which makes it fetch a profile from Apple.
    private func fetch(_ bundleID: String, _ team: String, _ rights: Rights, for device: Device?, replacing old: Pass?) async throws -> Pass {
        let place = folders.work.appendingPathComponent("Blank")
        try? FileManager.default.removeItem(at: place)
        try Blank.write(to: place)
        var words = ["xcodebuild", "-project", place.appendingPathComponent("Blank.xcodeproj").path, "-scheme", "Blank", "-configuration", "Release",
                     "-destination", device.map { "platform=iOS,id=\($0.udid)" } ?? "generic/platform=iOS", "-destination-timeout", "30",
                     "-derivedDataPath", place.appendingPathComponent("Built").path, "-allowProvisioningUpdates", "-allowProvisioningDeviceRegistration",
                     "DEVELOPMENT_TEAM=\(team)", "PRODUCT_BUNDLE_IDENTIFIER=\(bundleID)"]
        if let wanted = rights.wanted {
            let file = place.appendingPathComponent("Blank.entitlements")
            try PropertyListSerialization.data(fromPropertyList: wanted, format: .xml, options: 0).write(to: file)
            words.append("CODE_SIGN_ENTITLEMENTS=\(file.path)")
        }
        // Xcode is reported to keep a profile that's still good, so the old one is moved out of its way, and put back if this doesn't work.
        let moved = old.map { setAside(bundleID, team, $0.profile.uuid) } ?? []
        let result = await tools.run(words + ["build"], limit: 600)
        let app = place.appendingPathComponent("Built/Build/Products/Release-iphoneos/Blank.app"), embedded = app.appendingPathComponent("embedded.mobileprovision")
        guard result.ok, let data = try? Data(contentsOf: embedded), let profile = Profile(data) else {
            putBack(moved)
            throw Trouble.fromXcode(result.everything + (result.ok ? "\nerror: Xcode built without a profile" : ""), macLocked: await macLocked())
        }
        if let old, profile.until <= old.profile.until { putBack(moved) } else { for (_, aside) in moved { try? FileManager.default.moveItem(at: aside, to: aside.deletingPathExtension().appendingPathExtension("old")) } }
        let given = await tools.run("codesign", "-d", "--entitlements", "-", "--xml", app.path, limit: 60)
        guard given.ok, !given.out.isEmpty else { throw Trouble(.unknown, technical: given.everything) }
        guard let who = await identity(for: profile) else { throw Trouble(.noPrivateKey) }

        let base = folders.profiles.appendingPathComponent(Folders.safe("\(team)-\(bundleID)-\(rights.stamp)"))
        let file = base.appendingPathExtension("mobileprovision"), rightsFile = base.appendingPathExtension("plist")
        try data.write(to: file, options: .atomic)
        try given.out.write(to: rightsFile, options: .atomic)
        return Pass(profile: profile, file: file, rights: rightsFile, identity: who.sha, until: min(profile.until, who.until ?? profile.until))
    }

    private var asideFolder: URL { folders.profiles.appendingPathComponent("Set Aside") }

    private func setAside(_ bundleID: String, _ team: String, _ uuid: String) -> [(from: URL, aside: URL)] {
        try? FileManager.default.createDirectory(at: asideFolder, withIntermediateDirectories: true)
        var moved: [(URL, URL)] = []
        for (index, folder) in xcodeProfiles.enumerated() {
            for file in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] where file.pathExtension == "mobileprovision" {
                guard let profile = (try? Data(contentsOf: file)).flatMap(Profile.init), profile.uuid == uuid || profile.appID == "\(team).\(bundleID)" else { continue }
                let aside = asideFolder.appendingPathComponent("\(index) \(file.lastPathComponent)")
                try? FileManager.default.removeItem(at: aside)
                if (try? FileManager.default.moveItem(at: file, to: aside)) != nil { moved.append((file, aside)) }
            }
        }
        return moved
    }
    private func putBack(_ moved: [(from: URL, aside: URL)]) {
        for (from, aside) in moved where !FileManager.default.fileExists(atPath: from.path) { try? FileManager.default.moveItem(at: aside, to: from) }
    }

    /// Puts back what an interrupted renewal left aside, and forgets the ones that have run out.
    func tidyProfiles() {
        for file in (try? FileManager.default.contentsOfDirectory(at: asideFolder, includingPropertiesForKeys: nil)) ?? [] {
            let name = file.lastPathComponent
            if file.pathExtension == "mobileprovision", let index = name.first?.wholeNumberValue, index < xcodeProfiles.count {
                putBack([(xcodeProfiles[index].appendingPathComponent(String(name.dropFirst(2))), file)])
            } else if let profile = (try? Data(contentsOf: file)).flatMap(Profile.init), profile.until < now() { try? FileManager.default.removeItem(at: file) }
        }
    }

    // MARK: Signing

    /// Makes a signed copy of `ipa` for `device`. The IPA itself is only read. The signature should be good past `lasting`,
    /// and one that isn't good past `atLeast` is of no use.
    func sign(_ ipa: URL, build: Build, look: Look, team: String, for device: Device, lasting: Date, atLeast: Date, plainRights: Bool) async throws -> Signed {
        let files = FileManager.default
        let place = folders.work.appendingPathComponent(UUID().uuidString)
        var finished = false
        defer { if !finished { try? files.removeItem(at: place) } }
        try files.createDirectory(at: place, withIntermediateDirectories: true)
        try await IPAReader(tools: tools).refuseLinksOutside(ipa)
        let unpacked = await tools.run("ditto", "-x", "-k", ipa.path, place.path, limit: 300)
        guard unpacked.ok, let app = (try? files.contentsOfDirectory(at: place.appendingPathComponent("Payload"), includingPropertiesForKeys: nil))?.first(where: { $0.pathExtension == "app" }) else {
            throw Trouble(.damaged, technical: unpacked.everything)
        }
        guard IPAReader.linksStayInside(unpacked: app) else { throw Trouble(.damaged, technical: "error: the app has a link that leads outside it") }
        for name in ["Watch", "com.apple.WatchPlaceholder", "SC_Info"] { try? files.removeItem(at: app.appendingPathComponent(name)) }
        await tools.run("xattr", "-cr", app.path)

        // Read what each part may do before its signature is replaced.
        let extensions = Self.find(["appex"], in: app)
        var parts: [(url: URL, bundleID: String, rights: Rights)] = []
        for part in extensions + [app] {
            let info = Self.info(of: part)
            guard let id = info["CFBundleIdentifier"] as? String else { throw Trouble(.damaged, technical: "error: a part of the app has no identifier") }
            parts.append((part, id, Rights(wanted: plainRights ? nil : await rights(of: part))))
        }
        try await dress(app, in: look)

        var until = Date.distantFuture, issued = Date.distantFuture, identity = ""
        for part in Self.find(["framework", "dylib"], in: app) + parts.map(\.url) {
            let isPart = parts.first { $0.url == part }
            var words = ["codesign", "--force", "--generate-entitlement-der"]
            if let isPart {
                let pass = try await pass(isPart.bundleID, team, isPart.rights, for: device, lasting: lasting, atLeast: atLeast)
                let embedded = part.appendingPathComponent("embedded.mobileprovision")
                try? files.removeItem(at: embedded)
                try files.copyItem(at: pass.file, to: embedded)
                until = min(until, pass.until); issued = min(issued, pass.profile.issued); identity = pass.identity
                words += ["--entitlements", pass.rights.path]
            } else if identity.isEmpty {
                // Frameworks are signed before the app but by the same person.
                identity = try await pass(parts.last!.bundleID, team, parts.last!.rights, for: device, lasting: lasting, atLeast: atLeast).identity
            }
            let signed = await tools.run(words + ["--sign", identity, part.path], limit: 300)
            guard signed.ok else { throw Trouble.fromXcode(signed.everything, macLocked: await macLocked()) }
        }
        let check = await tools.run("codesign", "--verify", "--deep", "--strict", app.path, limit: 120)
        guard check.ok else { throw Trouble(.unknown, technical: check.everything) }
        finished = true
        return Signed(app: app, until: until, issued: issued, team: team)
    }

    func discard(_ signed: Signed) { try? FileManager.default.removeItem(at: signed.app.deletingLastPathComponent().deletingLastPathComponent()) }

    /// Parts of a kind, the deepest first, because what is inside has to be signed before what holds it.
    private static func find(_ kinds: [String], in app: URL) -> [URL] {
        var found: [String] = []
        let all = FileManager.default.enumerator(atPath: app.path)
        while let path = all?.nextObject() as? String {
            guard kinds.contains((path as NSString).pathExtension) else { continue }
            // A framework can hold links to its own parts.
            if (try? FileManager.default.destinationOfSymbolicLink(atPath: app.appendingPathComponent(path).path)) == nil { found.append(path) }
        }
        return found.sorted { ($0.split(separator: "/").count, $1) > ($1.split(separator: "/").count, $0) }.map { app.appendingPathComponent($0) }
    }

    private static func info(of bundle: URL) -> [String: Any] {
        (try? Data(contentsOf: bundle.appendingPathComponent("Info.plist"))).flatMap { try? PropertyListSerialization.propertyList(from: $0, format: nil) as? [String: Any] } ?? [:]
    }

    /// What a part was signed to do, rewritten for this team. nil when it's unsigned or asks for nothing special.
    private func rights(of part: URL) async -> [String: Any]? {
        let told = await tools.run("codesign", "-d", "--entitlements", "-", "--xml", part.path, limit: 60)
        guard told.ok, let list = try? PropertyListSerialization.propertyList(from: told.out, format: nil) as? [String: Any] else { return nil }
        return Self.rights(from: list)
    }

    static func rights(from list: [String: Any]) -> [String: Any]? {
        let whole = list["application-identifier"] as? String ?? ""
        let prefix = whole.split(separator: ".").first.map { $0 + "." } ?? ""
        func rewrite(_ value: Any) -> Any {
            if let text = value as? String, !prefix.isEmpty, text.hasPrefix(prefix) { return "$(AppIdentifierPrefix)" + text.dropFirst(prefix.count) }
            if let list = value as? [Any] { return list.map(rewrite) }
            return value
        }
        var wanted: [String: Any] = [:]
        for (key, value) in list where !["application-identifier", "com.apple.developer.team-identifier", "get-task-allow", "beta-reports-active"].contains(key) {
            // The keychain group every app gets anyway.
            if key == "keychain-access-groups", let groups = value as? [String], groups.allSatisfy({ $0 == whole || $0.hasSuffix(".*") }) { continue }
            wanted[key] = key == "aps-environment" ? "development" : rewrite(value)
        }
        return wanted.isEmpty ? nil : wanted
    }

    // MARK: Name and icon

    private func dress(_ app: URL, in look: Look) async throws {
        var info = Self.info(of: app)
        if let name = look.name {
            info["CFBundleDisplayName"] = name
            // A translated name would win over this one.
            for folder in (try? FileManager.default.contentsOfDirectory(at: app, includingPropertiesForKeys: nil)) ?? [] where folder.pathExtension == "lproj" {
                let file = folder.appendingPathComponent("InfoPlist.strings")
                guard let data = try? Data(contentsOf: file), var words = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any], words["CFBundleDisplayName"] != nil else { continue }
                words["CFBundleDisplayName"] = name
                try PropertyListSerialization.data(fromPropertyList: words, format: .binary, options: 0).write(to: file)
            }
        }
        if let icon = look.icon {
            let picture = folders.icon(icon)
            for (name, size) in [("60x60@2x", 120), ("60x60@3x", 180), ("76x76@2x~ipad", 152), ("83.5x83.5@2x~ipad", 167)] {
                let made = await tools.run("sips", "-z", "\(size)", "\(size)", picture.path, "--out", app.appendingPathComponent("DuoLoaderIcon\(name).png").path, limit: 60)
                guard made.ok else { throw Trouble(.unknown, technical: made.everything) }
            }
            // The app's own icon stays in Assets.car, with its other pictures. It's only no longer pointed at.
            let phone = ["DuoLoaderIcon60x60"], pad = phone + ["DuoLoaderIcon76x76", "DuoLoaderIcon83.5x83.5"]
            for (key, names) in [("CFBundleIcons", phone), ("CFBundleIcons~ipad", pad)] {
                info[key] = ["CFBundlePrimaryIcon": ["CFBundleIconFiles": names]]
            }
            info.removeValue(forKey: "CFBundleIconName")
        }
        try PropertyListSerialization.data(fromPropertyList: info, format: .binary, options: 0).write(to: app.appendingPathComponent("Info.plist"))
    }
}

/// The empty app. Building it is how Xcode is asked for a profile. It's never installed.
enum Blank {
    static func write(to folder: URL) throws {
        let files = FileManager.default
        try files.createDirectory(at: folder.appendingPathComponent("Blank.xcodeproj"), withIntermediateDirectories: true)
        try files.createDirectory(at: folder.appendingPathComponent("Blank"), withIntermediateDirectories: true)
        try Data("import SwiftUI\n@main struct Blank: App { var body: some Scene { WindowGroup { Color.clear } } }\n".utf8).write(to: folder.appendingPathComponent("Blank/Blank.swift"))
        try Data(project.utf8).write(to: folder.appendingPathComponent("Blank.xcodeproj/project.pbxproj"))
    }

    private static let settings = #"ALWAYS_SEARCH_USER_PATHS = NO; CLANG_ENABLE_MODULES = YES; SWIFT_VERSION = 5.0; SDKROOT = iphoneos; IPHONEOS_DEPLOYMENT_TARGET = 17.0; SWIFT_COMPILATION_MODE = wholemodule;"#
    private static let target = #"CODE_SIGN_STYLE = Automatic; GENERATE_INFOPLIST_FILE = YES; INFOPLIST_KEY_UILaunchScreen_Generation = YES; MARKETING_VERSION = 1.0; CURRENT_PROJECT_VERSION = 1; PRODUCT_BUNDLE_IDENTIFIER = example.duoloader.blank; PRODUCT_NAME = "$(TARGET_NAME)"; TARGETED_DEVICE_FAMILY = "1,2";"#
    private static let project = """
        // !$*UTF8*$!
        {
        	archiveVersion = 1;
        	classes = {};
        	objectVersion = 77;
        	objects = {
        		D10000000000000000000001 = {isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = Blank.app; sourceTree = BUILT_PRODUCTS_DIR; };
        		D10000000000000000000002 = {isa = PBXFileSystemSynchronizedRootGroup; path = Blank; sourceTree = "<group>"; };
        		D10000000000000000000003 = {isa = PBXGroup; children = (D10000000000000000000002, D10000000000000000000004, ); sourceTree = "<group>"; };
        		D10000000000000000000004 = {isa = PBXGroup; children = (D10000000000000000000001, ); name = Products; sourceTree = "<group>"; };
        		D10000000000000000000005 = {isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0; };
        		D10000000000000000000006 = {isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0; };
        		D10000000000000000000008 = {isa = PBXNativeTarget; buildConfigurationList = D10000000000000000000010; buildPhases = (D10000000000000000000005, D10000000000000000000006, ); buildRules = (); dependencies = (); fileSystemSynchronizedGroups = (D10000000000000000000002, ); name = Blank; productName = Blank; productReference = D10000000000000000000001; productType = "com.apple.product-type.application"; };
        		D10000000000000000000009 = {isa = PBXProject; attributes = {BuildIndependentTargetsInParallel = 1; }; buildConfigurationList = D10000000000000000000011; developmentRegion = en; hasScannedForEncodings = 0; knownRegions = (en, Base, ); mainGroup = D10000000000000000000003; preferredProjectObjectVersion = 77; productRefGroup = D10000000000000000000004; projectDirPath = ""; projectRoot = ""; targets = (D10000000000000000000008, ); };
        		D10000000000000000000010 = {isa = XCConfigurationList; buildConfigurations = (D10000000000000000000013, ); defaultConfigurationIsVisible = 0; defaultConfigurationName = Release; };
        		D10000000000000000000011 = {isa = XCConfigurationList; buildConfigurations = (D10000000000000000000015, ); defaultConfigurationIsVisible = 0; defaultConfigurationName = Release; };
        		D10000000000000000000013 = {isa = XCBuildConfiguration; buildSettings = {\(target) }; name = Release; };
        		D10000000000000000000015 = {isa = XCBuildConfiguration; buildSettings = {\(settings) }; name = Release; };
        	};
        	rootObject = D10000000000000000000009;
        }

        """
}
