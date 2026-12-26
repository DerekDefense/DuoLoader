import Foundation
import Observation

/// An app being added: where it comes from, which build, and which devices.
@MainActor @Observable public final class Draft {
    public private(set) var source: Source?
    public private(set) var releases: [Release] = []
    public private(set) var release: Release?
    /// More than one means that they have to pick.
    public private(set) var files: [Build] = []
    public private(set) var build: Build?
    public private(set) var icon: Data?
    public private(set) var looking = false
    public private(set) var progress: Double?
    public private(set) var trouble: Trouble?
    public var chosen: Set<String> = []
    /// Keep looking in the folder a local file came from.
    public var watches = true
    public private(set) var isOver = false

    @ObservationIgnored private let library: Library
    @ObservationIgnored private var turn = 0
    @ObservationIgnored private var closed = false

    public init(library: Library) {
        self.library = library
        library.drafts += 1
        let near = library.devices.filter { library.reachable.contains($0.id) }
        // Devices that have other apps from here are likely to want this one too.
        let used = Set(library.apps.flatMap { $0.copies.map(\.device) })
        chosen = used.isEmpty ? Set(near.map(\.id)) : used
    }
    /// Call when the sheet goes away.
    public func close() { if !closed { closed = true; library.drafts -= 1; turn += 1 } }

    public var isReady: Bool { build?.facts != nil && !chosen.isEmpty && !isOver }
    public var existing: ManagedApp? { build?.facts.flatMap { facts in library.apps.first { $0.bundleID == facts.bundleID } } }
    public var isLocal: Bool { if case .github = source { false } else { true } }

    public func startAgain() { turn += 1; source = nil; releases = []; release = nil; files = []; build = nil; icon = nil; trouble = nil; looking = false; progress = nil }

    public func look(at text: String) async {
        startAgain()
        let mine = turn
        guard let (owner, name) = GitHub.repository(in: text) else { trouble = Trouble(.repositoryGone); return }
        looking = true
        defer { if mine == turn { looking = false } }
        do {
            let found = try await library.github.releases(owner: owner, name: name)
            guard mine == turn else { return }
            guard !found.isEmpty else { trouble = Trouble(.noFile, about: "\(owner)/\(name)"); return }
            source = .github(owner: owner, name: name)
            releases = found
            looking = false
            await pick(found.first { !$0.prerelease } ?? found[0])
        } catch { if mine == turn { trouble = error as? Trouble ?? Trouble(.offline) } }
    }

    public func pick(_ release: Release) async {
        turn += 1
        self.release = release; files = release.files; build = nil; icon = nil; trouble = nil; progress = nil
        if files.count == 1 { await pick(files[0]) }
    }

    public func pick(_ file: Build) async {
        turn += 1
        let mine = turn
        build = file; icon = nil; trouble = nil; progress = 0
        do {
            let known = try await library.file(for: file) { [weak self] part in if self?.turn == mine { self?.progress = part } }
            let picture = await library.reader.icon(of: library.folders.file(of: known))
            guard mine == turn else { return }
            build = known; icon = picture; progress = nil
        } catch { if mine == turn { progress = nil; trouble = error as? Trouble ?? Trouble(.unknown) } }
    }

    /// A file or a folder on this Mac.
    public func open(_ url: URL) async {
        startAgain()
        turn += 1
        let mine = turn
        var isFolder: ObjCBool = false
        _ = FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder)
        if isFolder.boolValue {
            let names = ((try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []).filter { $0.lowercased().hasSuffix(".ipa") && !$0.hasPrefix(".") }
            let all = names.map { Build(id: url.appendingPathComponent($0).path, file: $0, date: Library.date(of: url.appendingPathComponent($0))) }.sorted { $0.date > $1.date }
            guard !all.isEmpty else { trouble = Trouble(.noFile, about: url.lastPathComponent); return }
            source = .folder(path: url.path)
            // One of each kind, the newest.
            var kinds: Set<String> = []
            files = all.filter { kinds.insert(Choosing.shape($0.file, tag: nil)).inserted }
            if files.count == 1 { await open(local: files[0], mine) }
        } else {
            source = .folder(path: url.deletingLastPathComponent().path)
            files = [Build(id: url.path, file: url.lastPathComponent, date: Library.date(of: url))]
            await open(local: files[0], mine)
        }
    }
    public func open(local file: Build) async { turn += 1; await open(local: file, turn) }
    private func open(local file: Build, _ mine: Int) async {
        looking = true
        defer { if mine == turn { looking = false } }
        do {
            let known = try await library.bringIn(URL(fileURLWithPath: file.id))
            let picture = await library.reader.icon(of: library.folders.file(of: known))
            guard mine == turn else { return }
            build = known; icon = picture
        } catch { if mine == turn { trouble = error as? Trouble ?? Trouble(.damaged) } }
    }

    /// Why this build can't go on a device, if it can't.
    public func obstacle(on device: Device) -> Trouble? {
        guard device.paired else { return Trouble(.notPaired) }
        guard let facts = build?.facts else { return nil }
        do { try Library.fits(facts, device); return nil } catch { return error as? Trouble }
    }

    /// Adds it and starts installing.
    public func finish() async -> UUID? {
        guard let build, let facts = build.facts, var source, !isOver else { return nil }
        isOver = true
        if case .folder = source, !watches { source = .file(path: "") }
        var app = ManagedApp(bundleID: facts.bundleID, originalName: facts.name, source: source, chosenFile: build.file, chosenTag: build.tag, wasOnlyFile: files.count == 1, latest: build)
        app.prereleases = build.prerelease
        // They chose this build over the newer ones, so those aren't offered as updates. Prereleases they were never asked about don't count.
        let passed = releases.flatMap(\.files).filter { $0.date > build.date && (build.prerelease || !$0.prerelease) }.flatMap(\.marks)
        let devices = library.devices.filter { chosen.contains($0.id) && obstacle(on: $0) == nil }.map(\.id)
        return await library.add(app, to: devices, skipping: passed)
    }
}
