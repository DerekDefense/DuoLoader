import Foundation
import Observation

/// An app on a device.
public struct Place: Hashable, Sendable {
    public var app: UUID
    public var device: String
    public init(app: UUID, device: String) { self.app = app; self.device = device }
}

/// Something worth telling someone who isn't looking at DuoLoader. A routine success never is.
public enum Notice: Hashable, Sendable {
    case newBuild(app: UUID)
    case needsPerson(Place)
    case expiring(Place)
}

/// The apps, the devices, and the work of making what is on the devices match what was asked for.
///
/// There is no list of jobs. Each app on a device has at most one `Want`, saved on disk. Whenever a device can be reached, whatever it wants is
/// put on it. So a device that was away gets the newest build once, however many came out meanwhile, and quitting DuoLoader loses nothing.
@MainActor @Observable public final class Library {
    public private(set) var apps: [ManagedApp] = []
    /// Every device seen so far, near or not.
    public private(set) var devices: [Device] = []
    public private(set) var reachable: Set<String> = []
    public private(set) var settings = Settings()
    public private(set) var activity: [Place: Activity] = [:]
    /// Builds being fetched ahead of time, by app.
    public private(set) var fetching: [UUID: Double] = [:]
    public private(set) var teams: [Team] = []
    /// When the longest lasting certificate of each team ends, of those this Mac can sign with. Looked up only if a copy's end depends on it.
    public private(set) var certificates: [String: Date] = [:]
    public private(set) var checking = false
    public private(set) var lastCheck: Date?
    /// Why the last look at GitHub didn't work, if it didn't.
    public private(set) var checkTrouble: Trouble?
    /// Why devices can't be listed at all.
    public private(set) var macTrouble: Trouble?
    public private(set) var lookedForDevices = false
    private var trusted: Set<String> = []

    @ObservationIgnored public var notify: (Notice) -> Void = { _ in }
    /// While someone is looking, devices are looked for more often.
    @ObservationIgnored public var isWatched = false
    @ObservationIgnored public let folders: Folders
    @ObservationIgnored private var tools: Toolbox
    @ObservationIgnored let github: GitHub
    @ObservationIgnored let now: @Sendable () -> Date
    @ObservationIgnored private var devicesDue = Date.distantPast
    @ObservationIgnored private var foldersDue = Date.distantPast
    @ObservationIgnored private var renewalsDue = Date.distantPast
    @ObservationIgnored private var githubQuietUntil = Date.distantPast
    /// Someone clicked and may be holding the device. Until then, DuoLoader looks every few seconds and doesn't wait long for one answer.
    @ObservationIgnored private var eagerUntil = Date.distantPast
    /// How long a device may take for its first answer meanwhile, one try after the other. Then it's asked anew, because a question that
    /// began while it slept can stay stuck after it woke. The third try is for one that is only slow.
    @ObservationIgnored var patience: [Double] = [10, 10, 20]
    /// The last look for devices was given up, so the next one may take longer.
    @ObservationIgnored private var isLookSlow = false
    @ObservationIgnored private var busyDevices: Set<String> = []
    @ObservationIgnored private var running: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored private var fetches: [String: Task<Build, Error>] = [:]
    @ObservationIgnored private var eraseAllowed: Set<Place> = []
    @ObservationIgnored private var lookedInside: [String: Date] = [:]
    @ObservationIgnored private var folderSizes: [String: String] = [:]
    @ObservationIgnored private var folderDone: Set<String> = []
    @ObservationIgnored private let signing = Turnstile()

    /// The public half of the key that DuoLight's releases are signed with.
    @ObservationIgnored private let key: String

    public init(folders: Folders = .standard, tools: Toolbox = Toolbox(), transport: Transport = GitHubOnly(), key: String = "", now: @escaping @Sendable () -> Date = { Date() }) {
        self.folders = folders; self.tools = tools; self.now = now; self.key = key
        github = GitHub(transport: transport)
        load()
    }

    var reader: IPAReader { IPAReader(tools: tools) }
    private var finder: Devices { Devices(tools: tools) }
    private var signer: Signer { let tools = tools; return Signer(tools: tools, folders: folders, macLocked: { await Self.macLocked(tools) }, now: now) }

    static func macLocked(_ tools: Toolbox) async -> Bool {
        let told = await tools.run("ioreg", "-n", "Root", "-d1", "-a", limit: 10)
        guard told.ok, let root = try? PropertyListSerialization.propertyList(from: told.out, format: nil) as? [String: Any] else { return false }
        return root["IOConsoleLocked"] as? Bool ?? false
    }

    // MARK: Keeping

    private func load() {
        folders.make()
        for leftover in (try? FileManager.default.contentsOfDirectory(at: folders.work, includingPropertiesForKeys: nil)) ?? [] { try? FileManager.default.removeItem(at: leftover) }
        guard let data = try? Data(contentsOf: folders.library) else { return }
        do {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .secondsSince1970
            let saved = try decoder.decode(Saved.self, from: data)
            apps = saved.apps; devices = saved.devices; settings = saved.settings; lastCheck = saved.lastCheck; trusted = saved.trusted
        } catch {
            // Never write over something that couldn't be read.
            try? FileManager.default.moveItem(at: folders.library, to: folders.home.appendingPathComponent("Library that couldn't be read \(Int(now().timeIntervalSince1970)).json"))
        }
    }

    private func save() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(Saved(apps: apps, devices: devices, settings: settings, lastCheck: lastCheck, trusted: trusted)) else { return }
        try? data.write(to: folders.library, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: folders.library.path)
    }

    private func change(_ id: UUID, _ work: (inout ManagedApp) -> Void) {
        guard let index = apps.firstIndex(where: { $0.id == id }) else { return }
        var app = apps[index]
        work(&app)
        if app != apps[index] { apps[index] = app; save() }
    }
    private func change(_ place: Place, _ work: (inout Copy) -> Void) {
        change(place.app) { app in
            guard let index = app.copies.firstIndex(where: { $0.device == place.device }) else { return }
            work(&app.copies[index])
        }
    }

    public func app(_ id: UUID?) -> ManagedApp? { apps.first { $0.id == id } }
    public func device(_ id: String) -> Device? { devices.first { $0.id == id } }
    public func copy(_ place: Place) -> Copy? { app(place.app)?.copies.first { $0.device == place.device } }

    // MARK: The clock

    /// Call once when DuoLoader opens.
    public func start() async {
        tools = await tools.findingXcode()
        signer.tidyProfiles()
        await lookForTeams()
        await tick()
    }

    /// Does whatever is due. The app calls it every few seconds; most of the time it does nothing.
    public func tick() async {
        let time = now()
        let waiting = apps.flatMap { app in app.copies.filter { $0.want != nil }.map { Place(app: app.id, device: $0.device) } }
        if time >= devicesDue, isWatched || !waiting.isEmpty || !lookedForDevices {
            devicesDue = time.addingTimeInterval(waiting.contains { isAwaited($0) && activity[$0] == nil } ? 3 : isWatched ? 15 : 60)
            await lookForDevices()
        }
        if time >= foldersDue { foldersDue = time.addingTimeInterval(15); await checkFolders() }
        if time >= githubQuietUntil, lastCheck == nil || time >= lastCheck!.addingTimeInterval(Double(settings.every) * 60) || lastCheck! > time { await checkGitHub() }
        if time >= renewalsDue { renewalsDue = time.addingTimeInterval(900); await lookForCertificates(); planRenewals() }
        pump()
    }

    /// After the Mac wakes or unlocks, everything that was put off is due again.
    public func wake() {
        devicesDue = .distantPast; renewalsDue = .distantPast
        for app in apps { for copy in app.copies where copy.trouble?.kind == .macLocked { change(Place(app: app.id, device: copy.device)) { $0.trouble = nil; $0.retryAt = nil } } }
    }

    /// Waits until nothing is going on.
    public func settle() async {
        while let task = running.values.first { await task.value }
    }

    private func run(_ work: @escaping @MainActor () async -> Void) {
        let id = UUID()
        running[id] = Task { await work(); self.running[id] = nil }
    }

    // MARK: Devices

    public func lookForDevices() async {
        do {
            let found = try await finder.list(limit: isLookSlow || !lookedForDevices ? 60 : 20)
            macTrouble = nil
            isLookSlow = found == nil
            guard let found else { lookedForDevices = true; pump(); return }
            for one in found {
                // A newer system, Developer Mode or trust is just what some of them were waiting for.
                if let was = device(one.device.id), was.system != one.device.system || was.developerMode != one.device.developerMode || was.paired != one.device.paired {
                    for app in apps { for copy in app.copies where copy.device == was.id && copy.trouble?.canEndElsewhere == true {
                        change(Place(app: app.id, device: was.id)) { $0.retryAt = nil; $0.trouble = nil }
                    } }
                }
                if let index = devices.firstIndex(where: { $0.id == one.device.id }) { devices[index] = one.device } else { devices.append(one.device) }
            }
            let near = Set(found.filter { $0.reachable && $0.device.paired }.map(\.device.id)), back = near.subtracting(reachable)
            reachable = near
            eraseAllowed = eraseAllowed.filter { near.contains($0.device) }
            for app in apps { for copy in app.copies where back.contains(copy.device) && copy.trouble?.passes == true {
                change(Place(app: app.id, device: copy.device)) { $0.trouble = nil; $0.retryAt = nil; $0.tries = 0 }
            } }
            lookedForDevices = true
            save()
            for id in near where !busyDevices.contains(id) && now().timeIntervalSince(lookedInside[id] ?? .distantPast) > 1800 { lookInside(id) }
        } catch {
            macTrouble = error as? Trouble
            lookedForDevices = true
        }
        pump()
    }

    /// Compares what DuoLoader remembers with what is really on the device.
    private func lookInside(_ id: String) {
        guard let device = device(id), apps.contains(where: { $0.copies.contains { $0.device == id && $0.build != nil && $0.want == nil } }) else { return }
        lookedInside[id] = now()
        busyDevices.insert(id)
        run { [self] in
            defer { busyDevices.remove(id); pump() }
            for app in apps {
                let place = Place(app: app.id, device: id)
                guard let copy = copy(place), let build = copy.build, copy.want == nil, copy.trouble == nil else { continue }
                // Something can go on this device now, which is more urgent.
                if self.apps.contains(where: { $0.copies.contains { $0.device == id && $0.want != nil && $0.trouble == nil } }) { lookedInside[id] = nil; return }
                do { noticeChange(place, build, try await finder.apps(on: device, bundleID: app.bundleID, limit: 20).first) }
                catch let trouble as Trouble where trouble.kind == .away { lookedInside[id] = now().addingTimeInterval(-1500); return }        // asleep, perhaps, so again in five minutes
                catch { continue }
            }
        }
    }

    /// Whether the device still has what DuoLoader put there. If not, that is remembered and nothing is done about it.
    @discardableResult private func noticeChange(_ place: Place, _ build: Build, _ seen: Seen?) -> Bool {
        guard let seen else {
            guard copy(place)?.seen == true else { return false }
            change(place) { $0.build = nil; $0.until = nil; $0.ends = nil; $0.want = nil; $0.trouble = Trouble(.removed) }
            return true
        }
        guard let facts = build.facts, seen.differs(from: facts) else {
            if copy(place)?.seen != true { change(place) { $0.seen = true } }
            return false
        }
        change(place) { $0.want = nil; $0.trouble = Trouble(.changedElsewhere, about: seen.version == facts.version ? "\(seen.version) (\(seen.number))" : seen.version) }
        return true
    }

    // MARK: Putting things on devices

    private func pump() {
        let time = now()
        for id in reachable where !busyDevices.contains(id) {
            guard let device = device(id) else { continue }
            let next = apps.first { app in
                guard let copy = app.copies.first(where: { $0.device == id }), copy.want != nil else { return false }
                guard let trouble = copy.trouble else { return true }
                // A renewal never gives up, whatever stopped it, as long as going on is safe.
                let again = trouble.passes || trouble.isAboutMac || trouble.canEndElsewhere || trouble.kind == .unknown && copy.want?.automatic == true
                    || copy.want?.reason == .renew && !trouble.isTheirDecision
                return again && (copy.retryAt ?? .distantFuture) <= time
            }
            guard let next else { continue }
            busyDevices.insert(id)
            run { [self] in
                await carry(Place(app: next.id, device: id), to: device)
                busyDevices.remove(id)
                pump()
            }
        }
    }

    /// Whether an attempt went through, judged by what is on the device now.
    static func landed(_ attempt: Attempt, _ seen: Seen?) -> Bool {
        guard let seen, let facts = attempt.build.facts, seen.version == facts.version, seen.number == facts.number else { return false }
        return seen.place != attempt.placeBefore || seen.place == nil && attempt.placeBefore == nil
    }

    private func carry(_ place: Place, to device: Device) async {
        let mayErase = eraseAllowed.remove(place) != nil
        defer { activity[place] = nil }
        guard let app = app(place.app), let start = copy(place), let want = start.want else { return }
        do {
            // A device that didn't answer is asked again quietly. Until it does, nothing has changed, and it can still be cancelled.
            let isQuiet = start.trouble?.kind == .away
            if !isQuiet { activity[place] = .checking }
            guard device.developerMode else { throw Trouble(.developerModeOff) }
            // Asking costs a second. Signing again only to be refused again costs much more.
            if start.trouble?.kind == .locked, await finder.isLocked(device) { throw Trouble(.locked) }
            let before = try await finder.apps(on: device, bundleID: app.bundleID, limit: isAwaited(place) ? patience[start.tries % patience.count] : 60).first
            if isQuiet {
                guard let still = copy(place)?.want, still.build.id == want.build.id, still.reason == want.reason else { return }
                activity[place] = .checking
            }

            // An earlier attempt may have worked without DuoLoader hearing of it.
            if let attempt = start.attempt {
                if Self.landed(attempt, before) { finish(place, attempt, seen: before); return }
                change(place) { $0.attempt = nil }
            }
            // A rule may only touch what DuoLoader put there. If they took the app off or put another build on, that was their decision.
            if want.automatic, let had = start.build, noticeChange(place, had, before) { return }

            if want.reason == .renew, start.ends == .certificate {
                let known = certificates
                await lookForCertificates()         // they may have made one just now
                if certificates != known { renewalsDue = .distantPast }         // then their other devices follow at once
                if !canMove(start) { throw Trouble(.renewalStuck) }
            }

            let team = try await chosenTeam()
            if before != nil, let earlier = start.team, earlier != team.id, !mayErase { throw Trouble(.wouldErase, about: team.id) }

            activity[place] = .downloading(0)
            let build = try await file(for: want.build) { [weak self] part in self?.activity[place] = .downloading(part) }
            guard let facts = build.facts else { throw Trouble(.damaged) }
            guard facts.bundleID == app.bundleID else { refuse(build, in: app.id); return }
            try Self.fits(facts, device)
            // iOS drops data shared through a group once no app may use the group. Copies from DuoLoader never had it, so only another one can lose it.
            if before != nil, start.build == nil, start.attempt == nil, start.mayReplace != true, let group = facts.unclaimedGroups?.first { throw Trouble(.mightLose, about: group) }

            activity[place] = .signing
            let time = now(), half = Self.renewalWindow(free: team.free ?? true)
            let least = want.reason == .renew ? (start.until ?? time).addingTimeInterval(3600) : time.addingTimeInterval(3600)
            let look = self.app(place.app)?.look ?? .original, plain = app.plainRights, signer = signer, source = folders.file(of: build)
            let signed = try await signing.through {
                try await signer.sign(source, build: build, look: look, team: team.id, for: device, lasting: max(least, time.addingTimeInterval(half)), atLeast: least, plainRights: plain)
            }
            defer { signer.discard(signed) }
            // It may have been cancelled, or a newer build may have come out, while this one was being signed.
            guard let current = copy(place), current.want?.build.id == want.build.id, current.want?.reason == want.reason, self.app(place.app)?.look == look else { return }
            if want.reason == .renew, signed.until < least { throw Trouble(.renewalStuck) }

            if mayErase, before != nil {
                if let trouble = await finder.uninstall(app.bundleID, from: device) { throw trouble }
                change(place) { $0.build = nil; $0.until = nil; $0.ends = nil; $0.team = nil; $0.seen = nil }
            }
            let attempt = Attempt(build: build, look: look, placeBefore: mayErase ? nil : before?.place, until: signed.until, issued: signed.issued, team: team.id, ends: signed.ends)
            change(place) { $0.attempt = attempt }
            activity[place] = .installing
            let trouble = await finder.install(signed.app, on: device)
            activity[place] = .checking
            let after = try? await finder.apps(on: device, bundleID: app.bundleID)
            if let after {
                if let trouble {
                    // The tool said no, or lost the device. Only believe it if the device agrees.
                    guard Self.landed(attempt, after.first) else { change(place) { $0.attempt = nil }; throw trouble }
                } else if let there = after.first, there.differs(from: facts) {
                    change(place) { $0.attempt = nil }
                    throw Trouble(.unknown, technical: "error: devicectl reported success, but the device has \(there.version)")
                }
            } else if let trouble { throw trouble }     // the attempt stays written down, and is judged when the device is back
            finish(place, attempt, seen: after?.first)
        } catch {
            var trouble = error as? Trouble ?? Trouble(.unknown, technical: "error: \(error.localizedDescription)")
            if trouble.kind == .tooManyApps, let there = try? await finder.apps(on: device), !there.isEmpty { trouble.about = Words.list(there.map(\.name).sorted()) }
            if trouble.kind == .wouldErase { trouble.about = team?.id }
            stop(place, trouble)
        }
    }

    private func finish(_ place: Place, _ attempt: Attempt, seen: Seen?) {
        let time = now(), reason = copy(place)?.want?.reason
        change(place) { copy in
            copy.build = attempt.build; copy.look = attempt.look; copy.until = attempt.until; copy.ends = attempt.ends; copy.issued = attempt.issued; copy.team = attempt.team; copy.installed = time; copy.seen = seen != nil
            copy.attempt = nil; copy.trouble = nil; copy.retryAt = nil; copy.renewAfter = nil; copy.tries = 0
            if copy.want?.build.id == attempt.build.id { copy.want = nil }
        }
        let name = device(place.device)?.name ?? "a device"
        // The update that stepped aside takes its place again, still with its reason, and is tried again soon.
        change(place) { copy in
            guard copy.want == nil, let held = copy.held else { return }
            copy.held = nil
            if held.want.build.id != copy.build?.id { copy.want = held.want; copy.trouble = held.trouble; copy.retryAt = time.addingTimeInterval(60) }
        }
        change(place.app) { app in
            // A name or icon chosen during the install still has to follow.
            if let index = app.copies.firstIndex(where: { $0.device == place.device }), app.copies[index].want == nil, !app.copies[index].look.sameOnDevice(as: app.look) {
                app.copies[index].want = Want(build: attempt.build, reason: .look, exact: true)
            }
            app.history.insert(Event(date: time, text: reason == .renew ? "Renewed on \(name)" : reason == .look ? "New name or icon on \(name)" : "\(attempt.build.title) installed on \(name)"), at: 0)
            app.history = Array(app.history.prefix(50))
        }
        lookedInside[place.device] = time
        tidy()
    }

    private func stop(_ place: Place, _ trouble: Trouble) {
        // Cancelled meanwhile, so it's nobody's trouble any more.
        guard let copy = copy(place), copy.want != nil else { return }
        let isNew = copy.trouble?.kind != trouble.kind, isAwaited = isAwaited(place), left = copy.until?.timeIntervalSince(now()) ?? 0
        let longer: [Double] = [60, 120, 300, 900, 1800]
        let wait: Double = switch trouble.kind {
        // Right after the end it's worth trying again, because Xcode replaces a certificate that is over.
        case .renewalStuck: left > 0 ? min(left + 300, 6 * 3600) : 6 * 3600
        case .away where isAwaited: 3
        case .away: longer[min(copy.tries, 2)]
        case .locked where isAwaited: 5
        case .macLocked: 600
        case .githubBusy: max(60, (trouble.about.flatMap(Double.init) ?? 0) - now().timeIntervalSince1970)
        case _ where trouble.isAboutMac: 3600
        case .locked: 20
        case .tooManyAppIDs, .tooManyDevices: 6 * 3600
        case _ where !trouble.passes: 3600
        default: longer[min(copy.tries, 4)]
        }
        change(place) {
            $0.trouble = trouble; $0.tries += 1; $0.retryAt = now().addingTimeInterval(wait)
            if trouble.kind == .renewalStuck {
                $0.renewAfter = now().addingTimeInterval(wait)
                $0.want = nil
                if let held = $0.held { $0.want = held.want; $0.trouble = held.trouble; $0.retryAt = now().addingTimeInterval(3600); $0.held = nil }
            }
        }
        defer { stepAsideForRenewal(place) }
        if trouble.kind == .away { devicesDue = min(devicesDue, now().addingTimeInterval(10)) }
        // They clicked and put the device down. It has to be unlocked, and only they can do that.
        let isWaitedFor = trouble.kind == .locked && copy.want?.automatic == false
        if isNew, isWaitedFor || !trouble.passes, trouble.kind != .renewalStuck { notify(.needsPerson(place)) }
    }

    static func fits(_ facts: IPAFacts, _ device: Device) throws {
        if let minimum = facts.minimumOS, !device.system.isEmpty, isVersion(device.system, below: minimum) { throw Trouble(.needsNewerSystem, about: minimum) }
        if !device.isPad, !facts.families.contains(1) { throw Trouble(.wrongDevice) }
    }

    private func chosenTeam() async throws -> Team {
        await lookForTeams()            // they may have signed in or out since
        guard let team = team else { throw Trouble(.noTeam) }
        return team
    }
    private func lookForTeams() async {
        teams = await signer.teams()
        guard let team else { return }
        // Back with the account that signed a copy, nothing would be erased any more.
        for app in apps { for copy in app.copies where [.wouldErase, .declinedErase].contains(copy.trouble?.kind) && copy.team == team.id && copy.trouble?.about != nil && copy.trouble?.about != team.id {
            change(Place(app: app.id, device: copy.device)) { $0.trouble = nil }
        } }
    }
    /// The team that signs. With several, a paid one unless they chose otherwise.
    public var team: Team? { teams.first { $0.id == settings.team } ?? teams.first { $0.free == false } ?? teams.first }

    // MARK: Files

    /// The file of a build, fetched and checked if it isn't here yet.
    func file(for build: Build, progress: @escaping @MainActor (Double) -> Void = { _ in }) async throws -> Build {
        let file = folders.file(of: build)
        if build.facts != nil, FileManager.default.fileExists(atPath: file.path) { return build }
        if let already = fetches[build.id] { return try await already.value }
        let github = github, reader = reader, work = folders.work, key = key, tools = tools
        let task = Task {
            let part = work.appendingPathComponent("\(UUID().uuidString).ipa")
            defer { try? FileManager.default.removeItem(at: part) }
            let isHere = FileManager.default.fileExists(atPath: file.path)
            if isHere { try FileManager.default.copyItem(at: file, to: part) }
            else { try await github.download(build, to: part) { fraction in Task { @MainActor in progress(fraction) } } }
            let size = (try? FileManager.default.attributesOfItem(atPath: part.path)[.size] as? NSNumber)?.intValue
            if build.size > 0, size != build.size { throw Trouble(.offline, technical: "error: only part of the file arrived") }
            let sum = await reader.digest(of: part)
            if let expected = build.sha256, sum != expected { throw Trouble(.damaged, technical: "error: the file isn't the one GitHub describes") }
            if !isHere, try await !SignedList.vouches(for: build, sum: sum ?? "", key: key, github: github, tools: tools) { throw Trouble(.unsigned, about: build.tag) }
            var known = build
            known.facts = try await reader.facts(of: part)
            try? FileManager.default.setAttributes([.posixPermissions: 0o400], ofItemAtPath: part.path)
            try? FileManager.default.removeItem(at: file)
            try FileManager.default.moveItem(at: part, to: file)
            return known
        }
        fetches[build.id] = task
        defer { fetches[build.id] = nil }
        let known = try await task.value
        for app in apps { change(app.id) { app in
            if app.latest.id == known.id { app.latest = known }
            for index in app.copies.indices where app.copies[index].want?.build.id == known.id { app.copies[index].want?.build = known }
        } }
        return known
    }

    /// Takes a copy of a local IPA. The file itself is left alone, and may be moved or deleted afterwards.
    func bringIn(_ url: URL) async throws -> Build {
        let part = folders.work.appendingPathComponent("\(UUID().uuidString).ipa")
        defer { try? FileManager.default.removeItem(at: part) }
        do { try FileManager.default.copyItem(at: url, to: part) } catch { throw Trouble(.noFile, about: url.lastPathComponent) }
        guard let sum = await reader.digest(of: part) else { throw Trouble(.damaged) }
        let size = (try? FileManager.default.attributesOfItem(atPath: part.path)[.size] as? NSNumber)?.intValue ?? 0
        var build = Build(id: "file-\(sum.prefix(24))", file: url.lastPathComponent, date: Self.date(of: url), size: size, sha256: sum)
        build.facts = try await reader.facts(of: part)
        let file = folders.file(of: build)
        if !FileManager.default.fileExists(atPath: file.path) {
            try? FileManager.default.setAttributes([.posixPermissions: 0o400], ofItemAtPath: part.path)
            try FileManager.default.moveItem(at: part, to: file)
        }
        return build
    }

    /// When a file became available here, which can be later than when it was made.
    static func date(of url: URL) -> Date {
        #if os(macOS)
        let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .addedToDirectoryDateKey])
        return max(values?.contentModificationDate ?? .distantPast, values?.addedToDirectoryDate ?? .distantPast)
        #else
        return (try? FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date) ?? .distantPast
        #endif
    }

    /// Deletes files nobody needs any more. What a device has stays, because renewing it takes the same build again.
    private func tidy() {
        let needed = Set(apps.flatMap { app in [app.latest] + app.choices + app.copies.flatMap { [$0.build, $0.want?.build, $0.held?.want.build, $0.attempt?.build].compactMap { $0 } } }.map { folders.file(of: $0).lastPathComponent })
        guard fetches.isEmpty, drafts == 0 else { return }
        for file in (try? FileManager.default.contentsOfDirectory(at: folders.builds, includingPropertiesForKeys: nil)) ?? [] where !needed.contains(file.lastPathComponent) { try? FileManager.default.removeItem(at: file) }
        let pictures = Set(apps.flatMap { app in [folders.originalIcon(of: app).lastPathComponent] + ([app.look] + app.copies.flatMap { [$0.look, $0.attempt?.look ?? .original] }).flatMap { [$0.icon, $0.placing?.picture].compactMap { $0 } } })
        for file in (try? FileManager.default.contentsOfDirectory(at: folders.icons, includingPropertiesForKeys: nil)) ?? [] where !pictures.contains(file.lastPathComponent) { try? FileManager.default.removeItem(at: file) }
    }
    /// Add sheets that are open. Their files belong to no app yet.
    @ObservationIgnored var drafts = 0

    // MARK: Newer builds

    /// Looks now, for every app or only for one. The others are left for when they're due.
    public func check(_ only: UUID? = nil) async {
        while checking { try? await Task.sleep(for: .milliseconds(50)) }     // so that a click is never lost
        await checkFolders(); await checkGitHub(only); pump()
    }

    private func checkGitHub(_ only: UUID? = nil) async {
        guard !checking else { return }
        checking = true
        defer { checking = false }
        if only == nil { lastCheck = now() }
        checkTrouble = nil
        var answers: [Source: Result<[Release], Trouble>] = [:]
        let wanted = app(only)?.source
        for app in apps where only == nil || app.source == wanted {
            guard case .github(let owner, let name) = app.source else { continue }
            if answers[app.source] == nil {
                do { answers[app.source] = .success(try await github.releases(owner: owner, name: name)) }
                catch { answers[app.source] = .failure(error as? Trouble ?? Trouble(.offline)) }
            }
            switch answers[app.source]! {
            case .success(let releases):
                change(app.id) { $0.checked = now(); if $0.trouble?.kind == .repositoryGone { $0.trouble = nil } }
                consider(releases, for: app.id)
            case .failure(let trouble) where trouble.kind == .repositoryGone:
                if app.trouble == nil { change(app.id) { $0.trouble = trouble } }
            case .failure(let trouble):
                checkTrouble = trouble
                if trouble.kind == .githubBusy {
                    githubQuietUntil = max(now().addingTimeInterval(300), Date(timeIntervalSince1970: trouble.about.flatMap(Double.init) ?? 0))
                    save()
                    return
                }
                // Try again soon, not in an hour, but not over and over either.
                githubQuietUntil = now().addingTimeInterval(300)
                lastCheck = now().addingTimeInterval(-Double(settings.every) * 60 + 300)
            }
        }
        save()
    }

    private func consider(_ releases: [Release], for id: UUID) {
        guard let app = app(id) else { return }
        for release in releases where app.prereleases || !release.prerelease {
            let files = release.files.filter { !app.hasSkipped($0) && $0.date > app.latest.date && !$0.isSame(as: app.latest) }
            switch Choosing.pick(from: files, chosen: app.chosenFile, chosenTag: app.chosenTag, wasOnly: app.wasOnlyFile && release.files.count == 1) {
            case .one(let build):
                if Choosing.isNewer(build, than: app.latest) { found(build, for: id); return }
            case .ask(let some):
                let choices = some.filter { Choosing.isNewer($0, than: app.latest) }
                guard !choices.isEmpty else { continue }
                if app.choices.map(\.id) != choices.map(\.id) || app.trouble?.kind != .whichFile {
                    change(id) { $0.choices = choices; $0.trouble = Trouble(.whichFile, about: release.tag) }
                    notify(.newBuild(app: id))
                }
                return
            case .none: continue
            }
        }
    }

    private func checkFolders() async {
        for app in apps {
            guard case .folder(let path) = app.source else { continue }
            guard let names = try? FileManager.default.contentsOfDirectory(atPath: path) else {
                if app.trouble == nil { change(app.id) { $0.trouble = Trouble(.folderGone, about: URL(fileURLWithPath: path).lastPathComponent) } }
                continue
            }
            if app.trouble?.kind == .folderGone { change(app.id) { $0.trouble = nil } }
            let files = names.filter { $0.lowercased().hasSuffix(".ipa") && !$0.hasPrefix(".") }.map { URL(fileURLWithPath: path).appendingPathComponent($0) }
            let newer = files.map { Build(id: $0.path, file: $0.lastPathComponent, date: Self.date(of: $0)) }.filter { $0.date > app.latest.date }.sorted { $0.date > $1.date }
            for one in newer {
                guard case .one = Choosing.pick(from: [one], chosen: app.chosenFile, chosenTag: nil, wasOnly: files.count == 1) else { continue }
                let url = URL(fileURLWithPath: one.id)
                let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.stringValue ?? ""
                let mark = "\(app.id)|\(one.id)|\(one.date.timeIntervalSince1970)|\(size)"
                if folderDone.contains(mark) { continue }
                // Still being copied if it changed since the last look. The next look comes in a few seconds.
                guard folderSizes[one.id] == mark else { folderSizes[one.id] = mark; foldersDue = now().addingTimeInterval(3); break }
                folderDone.insert(mark)
                guard let build = try? await bringIn(url), let facts = build.facts, let current = self.app(app.id) else { continue }
                if build.id == current.latest.id || current.skipped.contains(build.id) { continue }
                if facts.bundleID != current.bundleID { refuse(build, in: app.id); break }
                if let had = current.latest.facts?.version, isVersion(facts.version, below: had) { continue }
                found(build, for: app.id)
                break
            }
        }
    }

    private func found(_ build: Build, for id: UUID) {
        change(id) { app in
            app.latest = build; app.chosenFile = build.file; app.chosenTag = build.tag
            app.trouble = nil; app.choices = []
            // Whatever is still waiting for an older build gets this one instead.
            for index in app.copies.indices {
                if let held = app.copies[index].held, !held.want.exact { app.copies[index].held = Held(want: held.want, trouble: nil); app.copies[index].held?.want.build = build }
                guard let want = app.copies[index].want, !want.exact, want.reason == .install || want.reason == .update else { continue }
                app.copies[index].want?.build = build
                if app.copies[index].trouble?.kind != .wouldErase { app.copies[index].trouble = nil; app.copies[index].retryAt = nil; app.copies[index].tries = 0 }
            }
        }
        guard let app = app(id) else { return }
        switch app.policy {
        case .tell: if canUpdate(app) { notify(.newBuild(app: id)) }
        case .ready: getReady(id)
        case .install: update(id, automatic: true)
        }
        tidy()
        pump()
    }

    /// Fetches the newest build ahead of time.
    private func getReady(_ id: UUID) {
        guard let app = app(id), app.latest.facts == nil else { return }
        fetching[id] = 0
        run { [self] in
            defer { fetching[id] = nil }
            guard let build = try? await file(for: app.latest, progress: { [weak self] in self?.fetching[id] = $0 }) else { return }
            if build.facts?.bundleID != app.bundleID { refuse(build, in: id) }
        }
    }

    /// A file that turned out to be another app. It isn't installed, and they are asked.
    private func refuse(_ build: Build, in id: UUID) {
        change(id) { app in
            app.trouble = Trouble(.differentProduct, about: build.facts?.name ?? build.file)
            app.choices = [build]
            if app.latest.id == build.id, let had = app.copies.compactMap(\.build).max(by: { $0.date < $1.date }) { app.latest = had }
            for index in app.copies.indices {
                if app.copies[index].want?.build.id == build.id { app.copies[index].want = nil }
                if app.copies[index].held?.want.build.id == build.id { app.copies[index].held = nil }
            }
        }
        notify(.newBuild(app: id))
    }

    // MARK: Renewing

    /// How long before the end renewing starts. A week-long signature is renewed after half its life, so a device can be away for days.
    static func renewalWindow(free: Bool) -> TimeInterval { free ? 3.5 * 86400 : 30 * 86400 }
    static func renewalWindow(_ copy: Copy) -> TimeInterval {
        // Half of what was left of a certificate says nothing. There is a new one, or there will be, and changing to it early costs nothing.
        if copy.ends == .certificate { return renewalWindow(free: false) }
        guard let until = copy.until, let issued = copy.issued else { return 3.5 * 86400 }
        return min(until.timeIntervalSince(issued) / 2, 30 * 86400)
    }
    /// When running out becomes something to talk about.
    static func isShort(_ copy: Copy, at time: Date) -> Bool {
        guard copy.build != nil, let until = copy.until else { return false }
        return until.timeIntervalSince(time) < min(renewalWindow(copy), 14 * 86400) * 0.45       // a day and a half for a week
    }

    /// Whether what ends is the certificate, and this Mac has none that lasts longer. Then renewing can't move the end, and a new certificate can.
    public func needsCertificate(_ copy: Copy) -> Bool {
        guard copy.build != nil, copy.ends == .certificate, let until = copy.until, let team = copy.team else { return false }
        return certificates[team] ?? .distantPast < until.addingTimeInterval(3600)
    }
    /// Whether renewing can give a later end. In the last days it's tried in any case.
    private func canMove(_ copy: Copy) -> Bool { !needsCertificate(copy) || copy.until!.timeIntervalSince(now()) < Signer.lastDays }

    /// Finds out what the end of each copy depends on, and whether there is a newer certificate by now.
    private func lookForCertificates() async {
        for app in apps { for copy in app.copies where copy.build != nil && copy.ends == nil {
            guard let until = copy.until, let team = copy.team, let ends = await signer.ending(of: app.bundleID, team: team, until: until) else { continue }
            change(Place(app: app.id, device: copy.device)) { if $0.until == until { $0.ends = ends } }
        } }
        guard apps.contains(where: { $0.copies.contains { $0.ends == .certificate } }) else { return }
        let before = certificates, found = await signer.longestCertificates()
        if found != before { certificates = found }
        // A newer one is just what these were waiting for.
        for app in apps { for copy in app.copies where copy.trouble?.kind == .renewalStuck && copy.ends == .certificate && !needsCertificate(copy) {
            guard let team = copy.team, found[team] != before[team] else { continue }
            change(Place(app: app.id, device: copy.device)) { $0.trouble = nil; $0.renewAfter = nil }
        } }
    }

    private func planRenewals() {
        let time = now()
        for app in apps { for copy in app.copies {
            let place = Place(app: app.id, device: copy.device)
            guard let build = copy.build, let until = copy.until else { continue }
            if settings.renewal == .automatic, copy.want == nil, copy.trouble == nil || copy.trouble?.kind == .renewalStuck, (copy.renewAfter ?? .distantPast) <= time,
               until.timeIntervalSince(time) < Self.renewalWindow(copy), canMove(copy) {
                change(place) { $0.want = Want(build: build, reason: .renew, automatic: true, exact: true); $0.trouble = nil; $0.retryAt = nil }
            }
            // They asked, were told that only a new certificate helps, and there is time.
            else if copy.want == nil, copy.trouble?.kind == .renewalStuck, (copy.renewAfter ?? .distantPast) <= time, until.timeIntervalSince(time) >= Self.renewalWindow(copy) { change(place) { $0.trouble = nil } }
            if activity[place] == nil { stepAsideForRenewal(place) }
            // An update that's waiting renews it as well, so only tell them when time is really running out.
            if Self.isShort(copy, at: time), copy.warned != until {
                change(place) { $0.warned = until }
                if settings.renewal == .remind || until.timeIntervalSince(time) < 86400 * 1.6 || needsCertificate(copy) { notify(.expiring(place)) }
            }
        } }
    }

    /// An update that waits for its device renews it too. One that can't go on doesn't, so it makes room when renewing is due.
    private func stepAsideForRenewal(_ place: Place) {
        guard settings.renewal == .automatic, let copy = copy(place), let build = copy.build, let until = copy.until, let want = copy.want, want.reason != .renew,
              copy.trouble?.sparesRenewal == true, (copy.renewAfter ?? .distantPast) <= now(), until.timeIntervalSince(now()) < Self.renewalWindow(copy), canMove(copy) else { return }
        change(place) {
            $0.held = Held(want: want, trouble: copy.trouble)
            $0.want = Want(build: build, reason: .renew, automatic: true, exact: true); $0.trouble = nil; $0.retryAt = nil; $0.tries = 0
        }
    }

    public func renew(_ place: Place) {
        guard let build = copy(place)?.build else { return }
        change(place) { if let want = $0.want, want.reason != .renew { $0.held = Held(want: want, trouble: $0.trouble) } }
        change(place) { $0.want = Want(build: build, reason: .renew, exact: true); $0.trouble = nil; $0.retryAt = nil; $0.tries = 0 }
        hurry()
    }

    // MARK: What people ask for

    private func hurry() {
        devicesDue = .distantPast; eagerUntil = now().addingTimeInterval(600)
        run { [self] in await lookForDevices() }
    }

    /// Whether someone who clicked is still waiting for this.
    private func isAwaited(_ place: Place) -> Bool { copy(place)?.want?.automatic == false && now() < eagerUntil }

    /// Whether some device has an older build and nothing is under way to change that.
    public func canUpdate(_ app: ManagedApp) -> Bool { app.copies.contains { Self.isBehind($0, app) } }
    static func isBehind(_ copy: Copy, _ app: ManagedApp) -> Bool {
        guard let build = copy.build, !build.isSame(as: app.latest), copy.held == nil, !app.hasSkipped(app.latest) else { return false }
        if let want = copy.want, want.reason == .update || want.reason == .install { return false }
        return ![.wouldErase, .declinedErase].contains(copy.trouble?.kind)
    }

    public func update(_ id: UUID) { update(id, automatic: false) }
    private func update(_ id: UUID, automatic: Bool) {
        change(id) { app in
            for index in app.copies.indices where Self.isBehind(app.copies[index], app) {
                if automatic, let trouble = app.copies[index].trouble, !trouble.passes { continue }
                app.copies[index].want = Want(build: app.latest, reason: .update, automatic: automatic)
                app.copies[index].trouble = nil; app.copies[index].retryAt = nil; app.copies[index].tries = 0
            }
        }
        automatic ? pump() : hurry()
    }
    public func updateAll() { for app in apps where app.trouble?.kind != .differentProduct { update(app.id) } }

    /// Puts the newest build on one device, whatever happened there before.
    public func install(_ place: Place) {
        guard let app = app(place.app) else { return }
        change(place) { $0.want = Want(build: app.latest, reason: .install); $0.held = nil; $0.trouble = nil; $0.retryAt = nil; $0.tries = 0 }
        hurry()
    }

    /// Goes on after something was put right: for every device of this app that had the same trouble, and for every app if it was the account or Xcode.
    public func tryAgain(_ place: Place) {
        guard let kind = copy(place)?.trouble?.kind else { return }
        let aboutMac = copy(place)?.trouble?.isAboutMac == true
        for app in apps { for copy in app.copies where copy.want != nil && (copy.trouble?.isAboutMac == true && aboutMac || app.id == place.app && copy.trouble?.kind == kind) {
            change(Place(app: app.id, device: copy.device)) { $0.trouble = nil; $0.retryAt = nil; $0.tries = 0 }
        } }
        run { [self] in await lookForTeams(); hurry() }
    }

    public func canCancel(_ place: Place) -> Bool {
        guard copy(place)?.want != nil else { return false }
        return activity[place] == nil || activity[place] == .signing || { if case .downloading = activity[place] { true } else { false } }()
    }
    public func cancel(_ place: Place) {
        guard canCancel(place) else { return }
        eraseAllowed.remove(place)
        change(place) {
            // Cancelling a renewal puts it off for a day, and leaves an update that had made room for it.
            if $0.want?.reason == .renew { $0.renewAfter = now().addingTimeInterval(86400) }
            $0.want = $0.held?.want; $0.held = nil; $0.retryAt = now().addingTimeInterval(60)
            if $0.trouble?.kind != .wouldErase { $0.trouble = nil }
        }
    }

    /// They read what would be lost and said yes, for this app on this device, now.
    public func allowErasing(_ place: Place) {
        guard copy(place)?.trouble?.kind == .wouldErase || copy(place)?.trouble?.kind == .declinedErase, reachable.contains(place.device), let app = app(place.app) else { return }
        eraseAllowed.insert(place)
        change(place) { $0.want = $0.want ?? Want(build: app.latest, reason: .update); $0.want?.automatic = false; $0.trouble = nil; $0.retryAt = nil }
        pump()
    }
    /// They said no. Nothing changes, and DuoLoader doesn't ask again by itself.
    public func declineErasing(_ place: Place) { change(place) { $0.want = nil; $0.trouble = Trouble(.declinedErase, about: $0.trouble?.about) } }

    /// They read that shared data might be lost, and want this app on this device all the same.
    public func replaceAnyway(_ place: Place) {
        change(place) { $0.mayReplace = true; $0.want = $0.want ?? Want(build: app(place.app)!.latest, reason: .install); $0.trouble = nil; $0.retryAt = nil }
        hurry()
    }

    /// Stops looking after an app on this device. What is there stays there.
    public func leaveAsIs(_ place: Place) {
        change(place.app) { $0.copies.removeAll { $0.device == place.device } }
        tidy()
    }

    public func leaveOutCapabilities(_ place: Place) { change(place.app) { $0.plainRights = true }; tryAgain(place) }

    public func add(_ deviceID: String, to id: UUID) {
        guard let app = app(id), !app.copies.contains(where: { $0.device == deviceID }) else { return }
        change(id) { $0.copies.append(Copy(device: deviceID, want: Want(build: app.latest, reason: .install))) }
        hurry()
    }

    /// They picked this build themselves. The newer ones they passed over aren't offered again.
    public func choose(_ build: Build, for id: UUID, passing newer: [Build] = []) {
        change(id) { app in
            app.skipped.removeAll(where: build.marks.contains)
            app.skipped += newer.flatMap(\.marks)
        }
        found(build, for: id)
        update(id)
    }
    /// Not this one, or none of these.
    public func skip(_ id: UUID) {
        change(id) { app in
            app.skipped += app.choices.isEmpty ? app.latest.marks : app.choices.flatMap(\.marks)
            app.skipped = Array(app.skipped.suffix(400))
            app.choices = []
            if [.whichFile, .differentProduct].contains(app.trouble?.kind) { app.trouble = nil }
        }
        tidy()
    }

    public func set(policy: Policy, for id: UUID) {
        change(id) { $0.policy = policy }
        if policy == .install { update(id, automatic: true); hurry() } else if policy == .ready { getReady(id) }
    }
    public func set(prereleases: Bool, for id: UUID) {
        change(id) { app in
            app.prereleases = prereleases
            // A prerelease nobody has yet is no longer the newest one for them.
            if !prereleases, app.latest.prerelease, !app.copies.contains(where: { $0.build?.isSame(as: app.latest) == true || $0.want?.build.isSame(as: app.latest) == true }),
               let had = app.copies.compactMap(\.build).max(by: { $0.date < $1.date }) { app.latest = had }
        }
        run { [self] in await check() }
    }
    public func set(look: Look, for id: UUID) {
        change(id) { app in
            app.look = look
            for index in app.copies.indices {
                guard let build = app.copies[index].build, app.copies[index].want == nil || app.copies[index].want?.reason == .look, app.copies[index].trouble == nil else { continue }
                app.copies[index].want = app.copies[index].look.sameOnDevice(as: look) ? nil : Want(build: build, reason: .look, exact: true)
            }
        }
        hurry()
    }
    public func change(_ work: (inout Settings) -> Void) { work(&settings); save(); renewalsDue = .distantPast }

    /// DuoLoader stops looking after it. The app stays on the devices.
    public func forget(_ id: UUID) { apps.removeAll { $0.id == id }; save(); tidy() }

    /// A free account's apps open only after its owner has been trusted on the device, once.
    public func needsTrust(_ place: Place) -> Bool {
        guard let copy = copy(place), copy.build != nil, let id = copy.team, let until = copy.until, let issued = copy.issued else { return false }
        let free = teams.first { $0.id == id }?.free ?? (until.timeIntervalSince(issued) < 8 * 86400)
        return free && !trusted.contains("\(place.device) \(id)")
    }
    /// They followed the steps, on every device the steps were for.
    public func trustDone(_ id: UUID) {
        for copy in app(id)?.copies ?? [] where needsTrust(Place(app: id, device: copy.device)) { if let team = copy.team { trusted.insert("\(copy.device) \(team)") } }
        save()
    }

    /// Starts looking after an app. If it's here already, this becomes where it comes from.
    @discardableResult func add(_ new: ManagedApp, to chosen: [String], skipping: [String]) async -> UUID {
        var id = new.id
        if let old = apps.first(where: { $0.bundleID == new.bundleID }) {
            id = old.id
            change(id) { app in
                app.source = new.source; app.chosenFile = new.chosenFile; app.chosenTag = new.chosenTag; app.wasOnlyFile = new.wasOnlyFile
                app.prereleases = new.prereleases; app.latest = new.latest; app.skipped = skipping; app.trouble = nil; app.choices = []
            }
        } else {
            var app = new
            app.skipped = skipping
            apps.append(app)
            save()
        }
        if let app = app(id), let picture = await reader.icon(of: folders.file(of: new.latest)) { try? picture.write(to: folders.originalIcon(of: app)) }
        change(id) { app in
            if case .github = app.source { app.checked = now() }
            for device in chosen {
                let want = Want(build: new.latest, reason: .install)
                if let index = app.copies.firstIndex(where: { $0.device == device }) {
                    if app.copies[index].build?.isSame(as: new.latest) != true { app.copies[index].want = want; app.copies[index].trouble = nil }
                } else { app.copies.append(Copy(device: device, want: want)) }
            }
        }
        settings.ownAppsNoticeSeen = true
        save()
        hurry()
        return id
    }

    public func releases(of app: ManagedApp) async throws -> [Release] {
        guard case .github(let owner, let name) = app.source else { return [] }
        return try await github.releases(owner: owner, name: name)
    }
}
