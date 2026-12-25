import Foundation

/// An IPA can hold symbolic links. One that leads out of the app would make whatever writes to it, or below it, write somewhere else on
/// this Mac. So an IPA with such a link is refused before anything is unpacked. Links that stay inside the app are fine.
extension IPAReader {
    struct Entry: Equatable { var path: String; var isLink: Bool }

    func refuseLinksOutside(_ file: URL) async throws {
        let entries = try Self.entries(of: file)
        var links: [String: String] = [:]
        for entry in entries where entry.isLink {
            // A link's content is where it leads.
            let told = await tools.run("unzip", "-p", file.path, entry.path.replacingOccurrences(of: #"([\[\]*?\\])"#, with: #"\\$1"#, options: .regularExpression), limit: 30)
            guard told.ok, !told.out.isEmpty, let target = String(data: told.out, encoding: .utf8) else { throw Self.leadsOutside }
            links[Self.key(entry.path)] = target
        }
        guard Self.linksStayInside(entries, links) else { throw Self.leadsOutside }
    }

    private static var leadsOutside: Trouble { Trouble(.damaged, technical: "error: the archive has a link that leads outside the app") }

    private static func parts(_ path: String) -> [String] { path.split(separator: "/").map(String.init).filter { $0 != "." } }
    /// Macs usually see "A" and "a" as the same name.
    private static func key(_ path: String) -> String { parts(path).joined(separator: "/").lowercased() }

    static func linksStayInside(_ entries: [Entry], _ links: [String: String]) -> Bool {
        guard !links.isEmpty else { return true }
        var seen: Set<String> = []
        for entry in entries {
            let way = parts(entry.path)
            // Nothing may be unpacked through a link, or in place of one.
            for count in 1..<max(way.count, 1) where links[key(way.prefix(count).joined(separator: "/"))] != nil { return false }
            if links[key(entry.path)] != nil, !seen.insert(key(entry.path)).inserted || !entry.isLink { return false }
        }
        for (path, target) in links {
            // Payload, the app, and then the link itself.
            let way = parts(path), app = Array(way.prefix(2))
            guard way.count > 2, app[0] == "payload", app[1].hasSuffix(".app"), !target.hasPrefix("/") else { return false }
            var here = Array(way.dropLast()), ahead = parts(target.lowercased()), steps = 0
            while !ahead.isEmpty {
                steps += 1
                guard steps < 1000 else { return false }
                let next = ahead.removeFirst()
                if next == ".." { here.removeLast() } else { here.append(next) }
                guard here.count >= 2, Array(here.prefix(2)) == app else { return false }
                if let further = links[here.joined(separator: "/")] {
                    guard !further.hasPrefix("/") else { return false }
                    here.removeLast()
                    ahead = parts(further.lowercased()) + ahead
                }
            }
        }
        return true
    }

    /// The same question about what was really unpacked, asked before anything is written to it.
    static func linksStayInside(unpacked app: URL) -> Bool {
        let files = FileManager.default
        func isLink(_ url: URL) -> Bool { (try? files.destinationOfSymbolicLink(atPath: url.path)) != nil }
        guard !isLink(app), !isLink(app.deletingLastPathComponent()) else { return false }
        let home = app.resolvingSymlinksInPath().path + "/"
        let all = files.enumerator(atPath: app.path)
        while let path = all?.nextObject() as? String {
            let url = app.appendingPathComponent(path)
            if isLink(url), !(url.resolvingSymlinksInPath().path + "/").hasPrefix(home) { return false }
        }
        return true
    }

    /// The archive's table of contents, which also says what is a link.
    static func entries(of file: URL) throws -> [Entry] {
        let damaged = Trouble(.damaged, technical: "error: the archive's table of contents can't be read")
        guard let handle = try? FileHandle(forReadingFrom: file), let size = try? handle.seekToEnd() else { throw damaged }
        defer { try? handle.close() }
        func read(_ from: UInt64, _ count: Int) throws -> [UInt8] {
            try handle.seek(toOffset: from)
            guard let data = try handle.read(upToCount: count), data.count == count else { throw damaged }
            return [UInt8](data)
        }
        func number(_ bytes: [UInt8], _ at: Int, _ count: Int) -> UInt64 { (0..<count).reduce(0) { $0 | UInt64(bytes[at + $1]) << (8 * UInt64($1)) } }
        guard size >= 22 else { throw damaged }
        let start = size - min(size, 22 + 65535), tail = try read(start, Int(size - start))
        // The end record is last, followed only by a comment as long as it says.
        guard let end = stride(from: tail.count - 22, through: 0, by: -1).first(where: { tail[$0...].starts(with: [0x50, 0x4b, 5, 6]) && $0 + 22 + Int(number(tail, $0 + 20, 2)) == tail.count }) else { throw damaged }
        var length = number(tail, end + 12, 4), from = start + UInt64(end)
        if length == 0xffff_ffff || number(tail, end + 16, 4) == 0xffff_ffff || number(tail, end + 10, 2) == 0xffff, end >= 20, tail[(end - 20)...].starts(with: [0x50, 0x4b, 6, 7]) {
            let record = number(tail, end - 12, 8)                       // a very large archive has a second end record
            guard record < size, size - record >= 56 else { throw damaged }
            let large = try read(record, 56)
            guard large.starts(with: [0x50, 0x4b, 6, 6]) else { throw damaged }
            length = number(large, 40, 8); from = record
        }
        guard length <= from, length < 1 << 29 else { throw damaged }
        let table = try read(from - length, Int(length))
        var found: [Entry] = [], at = 0
        while at < table.count {
            guard at + 46 <= table.count, table[at...].starts(with: [0x50, 0x4b, 1, 2]) else { throw damaged }
            let name = Int(number(table, at + 28, 2)), rest = Int(number(table, at + 30, 2) + number(table, at + 32, 2))
            guard at + 46 + name + rest <= table.count else { throw damaged }
            found.append(Entry(path: String(decoding: table[(at + 46)..<(at + 46 + name)], as: UTF8.self), isLink: number(table, at + 40, 2) & 0o170000 == 0o120000))
            at += 46 + name + rest
        }
        return found
    }
}
