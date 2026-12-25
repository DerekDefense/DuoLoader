import Foundation

/// Looks into an IPA without unpacking or changing it.
struct IPAReader: Sendable {
    let tools: Toolbox

    func facts(of file: URL) async throws -> IPAFacts {
        let listing = await tools.run("unzip", "-Z1", file.path)
        let names = listing.text.split(separator: "\n").map(String.init)
        guard listing.ok, !names.isEmpty else { throw Trouble(.damaged, technical: listing.everything) }
        guard Self.staysInside(names) else { throw Trouble(.damaged, technical: "error: the archive has paths that lead outside it") }
        try await refuseLinksOutside(file)
        guard let inside = names.first(where: { $0.range(of: #"^Payload/[^/]+\.app/Info\.plist$"#, options: .regularExpression) != nil }) else {
            throw Trouble(.damaged, technical: "error: there is no app in this archive")
        }
        let base = String(inside.dropLast("Info.plist".count))
        if names.contains(where: { $0.hasPrefix(base + "SC_Info/") }) { throw Trouble(.fromAppStore) }
        // unzip reads [ and ] as patterns, so they're escaped.
        let pattern = inside.replacingOccurrences(of: #"([\[\]*?\\])"#, with: #"\\$1"#, options: .regularExpression)
        let info = await tools.run("unzip", "-p", file.path, pattern)
        guard info.ok, let plist = try? PropertyListSerialization.propertyList(from: info.out, format: nil) as? [String: Any] else {
            throw Trouble(.damaged, technical: info.everything)
        }
        var facts = try Self.facts(from: plist)
        facts.hasWatchApp = names.contains { $0.hasPrefix(base + "Watch/") }
        if !names.contains(base + "_CodeSignature/CodeResources"), let program = plist["CFBundleExecutable"] as? String, names.contains(base + program) {
            let code = await tools.run("unzip", "-p", file.path, (base + program).replacingOccurrences(of: #"([\[\]*?\\])"#, with: #"\\$1"#, options: .regularExpression))
            let groups = Self.groups(in: code.out)
            if !groups.isEmpty { facts.unclaimedGroups = groups }
        }
        return facts
    }

    /// Names such as group.com.example.app in a program.
    static func groups(in code: Data) -> [String] {
        let start = Data("group.".utf8), allowed = Set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-".utf8)
        var found: Set<String> = [], from = code.startIndex
        while let hit = code.range(of: start, in: from..<code.endIndex) {
            let end = code[hit.upperBound...].firstIndex { !allowed.contains($0) } ?? code.endIndex
            from = end
            if hit.lowerBound > code.startIndex, allowed.contains(code[hit.lowerBound - 1]) { continue }
            let name = String(decoding: code[hit.lowerBound..<end], as: UTF8.self)
            if name.split(separator: ".").count >= 3, !name.hasSuffix(".") { found.insert(name) }
        }
        return found.sorted()
    }

    static func staysInside(_ names: [String]) -> Bool {
        !names.contains { $0.hasPrefix("/") || $0.split(separator: "/").contains("..") }
    }

    static func facts(from plist: [String: Any]) throws -> IPAFacts {
        guard let id = plist["CFBundleIdentifier"] as? String, id.range(of: #"^[A-Za-z0-9.-]+$"#, options: .regularExpression) != nil else {
            throw Trouble(.damaged, technical: "error: the app has no usable bundle identifier")
        }
        let platforms = plist["CFBundleSupportedPlatforms"] as? [String] ?? []
        if !platforms.isEmpty, !platforms.contains("iPhoneOS") {
            let made = platforms.contains { $0.hasPrefix("XR") } ? "Apple Vision Pro" : platforms.contains { $0.contains("TV") } ? "Apple TV"
                : platforms.contains { $0.contains("Watch") } ? "Apple Watch" : platforms.contains { $0.contains("Simulator") } ? "the simulator" : "something else"
            throw Trouble(.notForDevices, about: made)
        }
        let name = plist["CFBundleDisplayName"] as? String ?? plist["CFBundleName"] as? String ?? plist["CFBundleExecutable"] as? String ?? id
        let version = plist["CFBundleShortVersionString"] as? String ?? plist["CFBundleVersion"] as? String ?? "1.0"
        let families = (plist["UIDeviceFamily"] as? [Any] ?? []).compactMap { ($0 as? Int) ?? ($0 as? NSNumber)?.intValue }
        return IPAFacts(bundleID: id, name: name, version: version, number: plist["CFBundleVersion"] as? String ?? version,
                        minimumOS: plist["MinimumOSVersion"] as? String, families: families.isEmpty ? [1] : families)
    }

    /// The best loose picture of its own icon, if Xcode left one.
    func icon(of file: URL) async -> Data? {
        let listing = await tools.run("unzip", "-Z1", file.path)
        let names = listing.text.split(separator: "\n").map(String.init).filter { $0.range(of: #"^Payload/[^/]+\.app/[^/]*Icon[^/]*\.png$"#, options: .regularExpression) != nil }
        let best = names.max { rank($0) < rank($1) }
        guard let best else { return nil }
        let picture = await tools.run("unzip", "-p", file.path, best.replacingOccurrences(of: #"([\[\]*?\\])"#, with: #"\\$1"#, options: .regularExpression))
        return picture.ok && !picture.out.isEmpty ? picture.out : nil
    }

    private func rank(_ name: String) -> Double {
        let points = name.range(of: #"\d+(\.\d+)?(?=x\d)"#, options: .regularExpression).flatMap { Double(name[$0]) } ?? 1
        let scale = name.contains("@3x") ? 3.0 : name.contains("@2x") ? 2 : 1
        return points * scale
    }

    func digest(of file: URL) async -> String? {
        let result = await tools.run("shasum", "-a", "256", file.path, limit: 300)
        guard result.ok, let first = result.text.split(separator: " ").first else { return nil }
        return first.trimmingCharacters(in: CharacterSet(charactersIn: "\\")).lowercased()
    }
}

/// Compares "18.4" with "18.10" the way people read them.
public func isVersion(_ a: String, below b: String) -> Bool {
    let parts = [a, b].map { $0.split(separator: ".").map { Int($0.prefix { $0.isNumber }) ?? 0 } }
    for i in 0..<max(parts[0].count, parts[1].count) {
        let x = i < parts[0].count ? parts[0][i] : 0, y = i < parts[1].count ? parts[1][i] : 0
        if x != y { return x < y }
    }
    return false
}
