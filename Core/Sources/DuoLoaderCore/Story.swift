import Foundation

/// What to say about an app, and the one useful thing to do about it. Every sentence about the state of things is written here,
/// so that the window, the menu bar and a notification never disagree.
public struct Line: Equatable, Sendable {
    public enum Tone: Sendable { case fine, news, busy, waiting, attention }
    public var tone: Tone
    /// A few words.
    public var text: String
    /// What to do, or what it means, for someone who doesn't know how signing works.
    public var detail: String?
    public var actions: [Act] = []
    public var place: Place?
}

public enum Act: Hashable, Sendable {
    case update, install, renew, tryAgain, review, replace, putBack, stopUsing, leaveOut, pickFile, skip, openXcode, trusted
    case link(String, String)

    public var title: String {
        switch self {
        case .update: "Update"
        case .install: "Install"
        case .renew: "Renew"
        case .tryAgain: "Try Again"
        case .review: "Review…"
        case .replace: "Install Anyway"
        case .putBack: "Put It Back"
        case .stopUsing: "Leave It"
        case .leaveOut: "Continue Without It"
        case .pickFile: "Choose File…"
        case .skip: "Skip This File"
        case .openXcode: "Open Xcode"
        case .trusted: "Done"
        case .link(let title, _): title
        }
    }
}

extension Trouble {
    /// The same, for someone who is adding an app and has to try again themselves.
    public func wordsWhileAdding() -> (title: String, detail: String) {
        let words = words(device: "the device", kind: "iPhone", app: "this app")
        return switch kind {
        case .offline: (words.title, "Check this Mac’s internet connection, and try again.")
        case .githubBusy: (words.title, "GitHub allows 60 requests an hour from one network address, which a VPN shares with others. Try again\(about.flatMap(Double.init).map { " after " + Words.time(Date(timeIntervalSince1970: $0)) } ?? " later").")
        default: (words.title, words.detail)
        }
    }

    /// `device` is its name, `kind` is "iPhone" or "iPad", `app` is the app's name.
    public func words(device: String, kind: String, app: String) -> (title: String, detail: String, actions: [Act]) {
        switch self.kind {
        case .away: ("\(device) isn’t nearby", "It goes on by itself when \(device) is back on this Mac’s Wi-Fi or connected with a cable.", [])
        case .preparing: ("Xcode is getting \(device) ready", "The first time, or after a system update, this takes a few minutes. It goes on by itself. Keep \(device) unlocked and nearby.", [])
        case .locked: ("Unlock \(device)", "It goes on by itself once \(device) is unlocked.", [])
        case .offline: ("Can’t reach GitHub", "DuoLoader tries again by itself. If it lasts, check this Mac’s internet connection.", [])
        case .githubBusy: ("GitHub asked DuoLoader to wait", "GitHub allows 60 requests an hour from one network address, which a VPN shares with others. DuoLoader goes on by itself\(about.flatMap(Double.init).map { " after " + Words.time(Date(timeIntervalSince1970: $0)) } ?? "").", [])
        case .macLocked: ("Waiting for this Mac to be unlocked", "Xcode can’t sign apps while the Mac is locked. It goes on by itself.", [])

        case .notPaired: ("Connect \(device) to this Mac", "Use a cable, unlock \(device), and tap Trust when it asks. You only do this once.", [.tryAgain])
        case .developerModeOff: ("Turn on Developer Mode", "On \(device), open Settings, then Privacy & Security, then Developer Mode, and turn it on. It restarts. You only do this once.", [.tryAgain])
        case .deviceFull: ("\(device) is full", "Free some space in Settings, then General, then \(kind) Storage.", [.tryAgain])
        case .tooManyApps: ("\(device) already has three apps", "A free Apple account can have three of its own apps on a device. Delete one of them from \(device)\(about.map { ": \($0)" } ?? ""). Deleting an app also deletes its data.", [.tryAgain])
        case .needsNewerSystem: ("Needs a newer \(kind == "iPad" ? "iPadOS" : "iOS")", "This build needs version \(about ?? "?") or later. On \(device), open Settings, then General, then Software Update.", [.tryAgain])
        case .wrongDevice: ("Made for iPad only", "This build doesn’t run on an iPhone.", [.stopUsing])

        case .signedOut: ("Sign in to Xcode again", "Xcode is no longer signed in to your Apple account. In Xcode, choose Settings, then Apple Accounts, and sign in. Then come back here.", [.openXcode, .tryAgain])
        case .noTeam: ("Sign in to Xcode", "DuoLoader uses the Apple account in Xcode. A free one is fine. In Xcode, choose Settings, then Apple Accounts, and add yours.", [.openXcode, .tryAgain])
        case .agreement: ("Apple has a new agreement for you", "Sign in on Apple’s developer website and accept it. Until then, Apple doesn’t let Xcode sign apps.", [.link("Open Website", "https://developer.apple.com/account"), .tryAgain])
        case .keychain: ("Let your Mac sign apps", "macOS asks for your Mac’s password so that “codesign” can use your signing key. Enter it and click Always Allow, and it won’t ask again.", [.tryAgain])
        case .noPrivateKey: ("This Mac can’t use your certificate", "The certificate was made on another Mac. In Xcode, choose Settings, then Apple Accounts, then your team, then Manage Certificates, and add an Apple Development certificate.", [.openXcode, .tryAgain])
        case .tooManyAppIDs: ("Apple’s limit of new apps is reached", "A free Apple account can sign ten different apps in seven days. Apps you already have aren’t affected. Try again in a few days.", [.tryAgain])
        case .tooManyDevices: ("Your account has no room for \(device)", "Apple limits how many devices an account can use for its own apps. A free account has three.", [.tryAgain])
        case .bundleIDTaken: ("Another account owns this app", "Its identifier is registered to a different Apple developer account. Sign in to Xcode with the account it belongs to, or change the identifier in the app’s project.", [.openXcode, .tryAgain])
        case .capability: ("Your account can’t sign \(about ?? "part of this app")", "This build uses \(about ?? "something") and a free Apple account doesn’t include it. The app can go on without it, but whatever depends on it won’t work.", [.leaveOut])
        case .noXcode: ("Install Xcode", "DuoLoader uses Xcode to sign and install apps. Get it from the App Store, open it once, and come back.", [.link("Open App Store", "macappstore://apps.apple.com/app/xcode/id497799835"), .tryAgain])
        case .xcodeSetup: ("Open Xcode once", "It has to finish setting itself up. Then come back here.", [.openXcode, .tryAgain])
        case .xcodeLicence: ("Accept Xcode’s licence", "Open Xcode and agree to its licence. Then come back here.", [.openXcode, .tryAgain])
        case .noPlatform: ("Xcode needs its iOS part", "In Xcode, choose Settings, then Components, and get iOS. It’s a large download.", [.openXcode, .tryAgain])

        case .wouldErase: ("Updating would erase its data", "The copy on \(device) was signed by a different account, and iOS won’t update across accounts. Nothing has been changed.", [.review])
        case .mightLose: ("Some of its data might be lost", "\(device) already has \(app), installed without DuoLoader. This build mentions the shared storage “\(about ?? "?")”, but it isn’t signed and doesn’t say that it may use it. Whatever the copy there keeps in that storage could be lost. Nothing has been changed.", [.stopUsing, .replace])
        case .declinedErase: ("Left as it is", "Updating \(app) on \(device) would erase its data, so DuoLoader leaves it alone.", [.review])
        case .removed: ("No longer on \(device)", "\(app) was deleted from \(device).", [.putBack, .stopUsing])
        case .changedElsewhere: ("Has another build\(about.map { ", \($0)" } ?? "")", "It wasn’t put there by DuoLoader, so it was left alone.", [.install, .stopUsing])

        case .differentProduct: ("The newest file is another app", "It holds “\(about ?? "?")”, which isn’t \(app). Nothing was installed. If you want both, add it as a new app.", [.skip])
        case .whichFile: ("Which file is \(app)?", "The files in \(about ?? "the newest release") have new names.", [.pickFile])
        case .noFile: ("No IPA found", about.map { "There is no .ipa file in \($0)." } ?? "There is no .ipa file there.", [])
        case .repositoryGone: ("Repository not found", about.map { "\($0) doesn’t exist, or it’s private. DuoLoader works with public repositories." } ?? "Paste a link such as github.com/name/app.", [])
        case .folderGone: ("Can’t find the folder “\(about ?? "?")”", "It was moved, renamed or deleted, or macOS keeps DuoLoader out. See Privacy & Security, then Files & Folders, in System Settings.", [])
        case .unsigned: ("This isn’t from DuoLight’s maker", "\(about ?? "It") isn’t signed the way DuoLight is. Nothing was installed.", [.tryAgain])
        case .damaged: ("This file is damaged", "It isn’t a complete IPA. Nothing was installed.", [.tryAgain])
        case .notForDevices: ("Not made for iPhone or iPad", "This build is for \(about ?? "something else").", [])
        case .fromAppStore: ("This came from the App Store", "Apps from the App Store are locked to their buyer. DuoLoader is for apps you build yourself.", [])
        case .renewalStuck: ("Signing couldn’t be renewed yet", "Xcode keeps handing back the old signature. DuoLoader keeps trying. If it does run out, \(app) opens again after the next renewal, with its data.", [.renew])
        case .unknown: ("That didn’t work", "Apple’s tools stopped with a message DuoLoader doesn’t know. The details may help.", [.tryAgain])
        }
    }
}

public enum Words {
    static func list(_ names: [String]) -> String {
        switch names.count { case 0: ""; case 1: names[0]; default: names.dropLast().joined(separator: ", ") + " and " + names.last! }
    }
    private static func format(_ pattern: String) -> DateFormatter {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US"); format.setLocalizedDateFormatFromTemplate(pattern)
        return format
    }
    public static func time(_ date: Date) -> String {
        let format = DateFormatter()
        format.locale = .current; format.dateStyle = .none; format.timeStyle = .short
        return format.string(from: date)
    }
    static func moment(_ date: Date, from now: Date) -> String { let day = day(date, from: now); return day == "today" ? time(date) : day }
    /// "today", "tomorrow", "Thursday", "March 3".
    public static func day(_ date: Date, from now: Date) -> String {
        let calendar = Calendar.current
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day ?? 0
        return switch days {
        case 0: "today"
        case 1: "tomorrow"
        case -1: "yesterday"
        case 2...6: format("EEEE").string(from: date)
        case -320...320: format("MMMMd").string(from: date)
        default: format("MMMMdyyyy").string(from: date)
        }
    }
}

extension Library {
    /// What to call a build next to the others. Builds that share a version need more than that to be told apart.
    public func name(of build: Build, in app: ManagedApp) -> String {
        guard let facts = build.facts, let other = app.copies.compactMap(\.build).first(where: { !$0.isSame(as: build) && $0.title == build.title }) else { return build.title }
        return other.facts?.number != facts.number ? "\(build.title) (\(facts.number))" : "\(build.title) of \(Words.moment(build.date, from: now()))"
    }

    /// How long a copy opens, and why not longer.
    private func signed(_ copy: Copy) -> String? {
        guard let until = copy.until else { return nil }
        let why = switch copy.ends { case .permission: ", when Apple’s permission for the app ends"; case .certificate: ", when your signing certificate ends"; case nil: "" }
        return "Signed until \(Words.day(until, from: now()))\(why)"
    }

    /// Whether a certificate that ends is worth talking about: a month before, or because they tried to renew. A copy that is being changed or has another trouble comes first.
    private func asksForCertificate(_ copy: Copy) -> Bool {
        guard needsCertificate(copy), copy.want == nil, copy.trouble == nil || copy.trouble?.kind == .renewalStuck, let left = copy.until?.timeIntervalSince(now()), left > 0 else { return false }
        return left < Self.renewalWindow(free: false) || copy.trouble != nil
    }
    private func certificateLine(_ copy: Copy, _ app: ManagedApp) -> Line {
        Line(tone: Self.isShort(copy, at: now()) ? .attention : .news, text: "Your signing certificate ends \(Words.day(copy.until!, from: now()))",
             detail: "\(app.name) stops opening then, and only a new certificate changes that. In Xcode, choose Settings, then Apple Accounts, then your team, then Manage Certificates. Click +, and choose Apple Development. Don’t delete the old one. Then come back here and click Renew.",
             actions: [.openXcode, .renew], place: Place(app: app.id, device: copy.device))
    }

    private func words(_ trouble: Trouble, _ app: ManagedApp, _ device: Device?) -> Line {
        let words = trouble.words(device: device?.name ?? "the device", kind: device?.isPad == true ? "iPad" : "iPhone", app: app.name)
        let tone: Line.Tone = trouble.kind == .declinedErase ? .fine : trouble.passes ? .waiting : .attention
        return Line(tone: tone, text: words.title, detail: words.detail, actions: words.actions, place: device.map { Place(app: app.id, device: $0.id) })
    }

    public static func words(for activity: Activity, title: String) -> String {
        switch activity {
        case .preparing, .checking: "Checking…"
        case .downloading(let part): part > 0 && part < 1 ? "Downloading \(title), \(Int(part * 100))%" : "Downloading \(title)…"
        case .signing: "Signing \(title)…"
        case .installing: "Installing \(title)…"
        }
    }

    /// What is true of an app on one device.
    public func line(for copy: Copy, of app: ManagedApp) -> Line {
        let place = Place(app: app.id, device: copy.device), device = device(copy.device), name = device?.name ?? "the device"
        let time = now(), near = reachable.contains(copy.device)
        func line(_ tone: Line.Tone, _ text: String, _ detail: String? = nil, _ actions: [Act] = []) -> Line { Line(tone: tone, text: text, detail: detail, actions: actions, place: place) }
        let title = copy.want.map { self.name(of: $0.build, in: app) } ?? ""

        if let activity = activity[place] { return line(.busy, Self.words(for: activity, title: title)) }
        let ends = copy.until.map { Words.day($0, from: time) } ?? ""
        let ending = copy.until.map { $0 <= time ? "It stopped opening \(ends). " : "It stops opening \(ends). " } ?? ""
        if let trouble = copy.trouble, !trouble.passes {
            var said = words(trouble, app, device)
            if trouble.kind == .declinedErase, let build = copy.build { said.text = "Stays at \(self.name(of: build, in: app))" }
            // There is a newer certificate, and Xcode didn't use it. They made it for this, so they hear of it.
            let isUnused = copy.ends == .certificate && !needsCertificate(copy)
            if trouble.kind == .renewalStuck, asksForCertificate(copy) || !Self.isShort(copy, at: time) && !isUnused { /* said below, or there is time, and nothing for them to do */ }
            else { if Self.isShort(copy, at: time), ![.removed, .changedElsewhere].contains(trouble.kind) {
                said.detail = ending + (said.detail ?? "")
                // They renew by hand, and this trouble is only about the newer build.
                if settings.renewal == .remind, trouble.sparesRenewal, !said.actions.contains(.renew) { said.actions.insert(.renew, at: 0) }
            }; return said }
        }
        if let want = copy.want {
            if near, copy.trouble?.kind == .away { return line(.waiting, "\(name) doesn’t answer", "If it’s asleep, wake it. It goes on by itself.") }
            if near, let trouble = copy.trouble { return words(trouble, app, device) }
            let detail = Self.isShort(copy, at: time) ? ending + "Bring \(name) near this Mac to renew it. Its data is safe." : nil
            if near { return line(.busy, want.reason == .renew ? "Renewing next" : want.reason == .look ? "New look is next" : "\(title) is next") }
            return switch want.reason {
            case .install, .update: line(detail == nil ? .waiting : .attention, "Gets \(title) when it’s back", detail ?? (want.automatic ? nil : "If it’s here and asleep, wake it. It goes on by itself."))
            case .renew: line(detail == nil ? .waiting : .attention, detail == nil ? "Renews when it’s back" : "Bring \(name) near this Mac", detail)
            case .look: line(.waiting, "Gets the new look when it’s back")
            }
        }
        guard let build = copy.build else { return line(.fine, "Not installed", nil, [.install]) }
        if asksForCertificate(copy), copy.trouble != nil || Self.isShort(copy, at: time) { return certificateLine(copy, app) }
        if Self.isShort(copy, at: time) {
            return line(.attention, copy.until! <= time ? "Needs renewing" : "Stops opening \(ends)", copy.until! <= time ? "\(app.name) won’t open on \(name) until its signing is renewed. Its data is safe." : "Renewing keeps it opening, with its data.", [.renew])
        }
        if needsTrust(place) {
            return line(.news, "Allow it once", "Before the first app from your Apple account opens: on \(name), open Settings, then General, then VPN & Device Management. Tap your name, then Trust.", [.trusted])
        }
        if Self.isBehind(copy, app) { return line(.news, "Has \(self.name(of: build, in: app))", signed(copy)) }
        return line(.fine, self.name(of: build, in: app), signed(copy))
    }

    /// The one thing worth knowing about an app now.
    public func line(for app: ManagedApp) -> Line {
        let lines = app.copies.map { ($0, line(for: $0, of: app)) }
        func names(_ copies: [Copy]) -> String { Words.list(copies.map { device($0.device)?.name ?? "a device" }) }

        if let busy = lines.first(where: { activity[Place(app: app.id, device: $0.0.device)] != nil }) {
            // Both installing at once is one thing to them.
            let same = lines.filter { $0.1.text == busy.1.text }
            return Line(tone: .busy, text: busy.1.text.replacingOccurrences(of: "…", with: ""), detail: "For \(names(same.map(\.0)))", place: busy.1.place)
        }
        if let trouble = app.trouble { return words(trouble, app, nil) }
        if let bad = lines.first(where: { $0.1.tone == .attention }) { return bad.1 }
        let behind = app.copies.filter { Self.isBehind($0, app) }
        if !behind.isEmpty {
            if let part = fetching[app.id] { return Line(tone: .busy, text: part > 0 ? "Getting \(name(of: app.latest, in: app)), \(Int(part * 100))%" : "Getting \(name(of: app.latest, in: app))", detail: "For \(names(behind))", actions: [.update]) }
            let away = behind.filter { !reachable.contains($0.device) }
            let back = "when \(away.count == 1 ? "it’s" : "they’re") back"
            let whom = away.isEmpty ? names(behind) : away.count == behind.count ? "\(names(behind)), \(back)" : "\(names(behind.filter { reachable.contains($0.device) })) now, and \(names(away)) \(back)"
            return Line(tone: .news, text: "\(name(of: app.latest, in: app)) is \(app.latest.facts == nil ? "available" : "ready")", detail: "For \(whom)", actions: [.update])
        }
        let untrusted = app.copies.filter { needsTrust(Place(app: app.id, device: $0.device)) && $0.want == nil }
        if let first = untrusted.first {
            var said = line(for: first, of: app)
            said.text = "Allow it once on \(names(untrusted))"
            if untrusted.count > 1 { said.detail = said.detail?.replacingOccurrences(of: "on \(names([first])), open", with: "on each device, open") }
            return said
        }
        if let news = lines.first(where: { $0.1.tone == .news }) { return news.1 }
        if let copy = app.copies.first(where: asksForCertificate) { return certificateLine(copy, app) }
        let waiting = lines.filter { $0.1.tone == .waiting }
        if let first = waiting.first {
            let name = names([first.0])
            if first.0.trouble != nil, reachable.contains(first.0.device) { return first.1 }
            let title = first.0.want.map { self.name(of: $0.build, in: app) } ?? ""
            let text = switch first.0.want?.reason { case .renew: "\(name) renews when it’s back"; case .look: "\(name) gets the new look when it’s back"; default: "\(name) gets \(title) when it’s back" }
            return Line(tone: .waiting, text: text, place: first.1.place)
        }
        if let busy = lines.first(where: { $0.1.tone == .busy }) { return busy.1 }
        guard app.copies.contains(where: { $0.build != nil }) else { return Line(tone: .fine, text: app.copies.isEmpty ? "On no device" : "Not installed") }
        // Only true if it is. A build they skipped, or a copy they chose to leave alone, is behind on purpose.
        let left = app.copies.filter { $0.trouble?.kind == .declinedErase }
        if let first = left.first, let build = first.build { return Line(tone: .fine, text: "Stays at \(name(of: build, in: app)) on \(names(left))") }
        if app.copies.contains(where: { $0.build?.isSame(as: app.latest) == false }) { return Line(tone: .fine, text: "\(name(of: app.latest, in: app)) was skipped") }
        return Line(tone: .fine, text: "Up to date")
    }

    /// The line of one device, for a place where the device isn't named.
    public func sentence(for copy: Copy, of app: ManagedApp) -> String {
        let name = device(copy.device)?.name ?? "A device", text = line(for: copy, of: app).text
        for verb in ["Gets ", "Renews "] where text.hasPrefix(verb) { return "\(name) \(verb.lowercased())\(text.dropFirst(verb.count))" }
        return "\(name): \(text)"
    }

    /// Where pressing Update will put what, in full.
    public func updateMeans(_ app: ManagedApp) -> String {
        let behind = app.copies.filter { Self.isBehind($0, app) }
        return "Installs \(name(of: app.latest, in: app)) on \(Words.list(behind.map { device($0.device)?.name ?? "a device" })). Your data stays."
    }

    /// Apps in the order they matter now.
    public var newsworthy: [ManagedApp] {
        func rank(_ app: ManagedApp) -> Int { switch line(for: app).tone { case .attention: 0; case .news: 1; case .busy: 2; case .waiting: 3; case .fine: 4 } }
        return apps.enumerated().map { ($0.offset, rank($0.element), $0.element) }.filter { $0.1 < 4 }.sorted { ($0.1, $0.0) < ($1.1, $1.0) }.map(\.2)
    }
}
