import Foundation

/// Reads the public page of a repository's releases, as a browser gets it. GitHub's API answers only 60 questions an hour for one network
/// address, and behind a VPN many people share that address. The page has no such limit.
enum ReleasePage {
    struct Entry: Equatable {
        /// owner/name as GitHub writes it, which can differ from what was pasted, such as after a change of name.
        var path: String
        /// The tag as it stands in links.
        var link: String
        var title: String?, date: Date?, prerelease: Bool, notes: String?
        var tag: String { link.removingPercentEncoding ?? link }
        /// Where the page itself gets the list of files from.
        var files: URL? { URL(string: "https://github.com/\(path)/releases/expanded_assets/\(link)") }
    }

    /// Newest first. Each release ends with the place where its files are listed.
    static func entries(_ page: String) -> [Entry] {
        let parts = page.components(separatedBy: "/releases/expanded_assets/")
        return zip(parts, parts.dropFirst()).compactMap { before, after in
            let link = plain(String(after.prefix { !"\"?#<> ".contains($0) }))
            guard !link.isEmpty, let start = before.range(of: "src=\"", options: .backwards) else { return nil }
            let path = before[start.upperBound...].replacingOccurrences(of: "https://github.com", with: "").trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            guard path.range(of: #"^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$"#, options: .regularExpression) != nil else { return nil }
            let body = notes(in: before), head = body.map { before[..<$0.lowerBound] } ?? before[...], foot = body.map { before[$0.upperBound...] } ?? ""
            let title = head.range(of: "/releases/tag/\(link)\"", options: .backwards).flatMap { found in
                head[found.upperBound...].range(of: #">[^<]+</a>"#, options: .regularExpression).map { plain(String(head[$0].dropFirst().dropLast(4))).trimmingCharacters(in: .whitespacesAndNewlines) }
            }
            return Entry(path: path, link: link, title: title, date: date(in: head), prerelease: [head, foot].contains { $0.range(of: #">\s*Pre-release\s*<"#, options: .regularExpression) != nil }, notes: body.map { text(String(before[$0])) })
        }
    }

    /// The files of one release, without their exact size, which isn't there. Nothing if this isn't a list of files: every release has its source code at least.
    static func files(_ list: String, of entry: Entry) -> [Build]? {
        guard list.contains("/\(entry.path)/archive/") || list.contains("/\(entry.path)/releases/download/") else { return nil }
        return list.components(separatedBy: "<li").dropFirst().compactMap { row in
            guard let start = row.range(of: "/\(entry.path)/releases/download/") else { return nil }
            // A tag may have slashes in it. A file may not.
            let link = plain(String(row[start.upperBound...].prefix { !"\"?#<> ".contains($0) }))
            guard let slash = link.lastIndex(of: "/"), link[..<slash].removingPercentEncoding == entry.tag, let file = link[link.index(after: slash)...].removingPercentEncoding, !file.isEmpty,
                  let url = URL(string: "https://github.com/\(entry.path)/releases/download/\(link)"), let made = date(in: row[...]) ?? entry.date else { return nil }
            let sum = row.range(of: #"sha256:[0-9a-f]{64}"#, options: .regularExpression).map { String(row[$0].dropFirst(7)) }
            return Build(id: "github-" + (sum ?? "\(entry.path)-\(entry.tag)-\(file)-\(Int(made.timeIntervalSince1970))"), file: file, tag: entry.tag, date: max(made, entry.date ?? made),
                         prerelease: entry.prerelease, notes: entry.notes, sha256: sum, download: url)
        }
    }

    private static func date(in text: Substring) -> Date? {
        text.range(of: #"datetime="[0-9-]+T[0-9:]+Z""#, options: .regularExpression).flatMap { ISO8601DateFormatter().date(from: String(text[$0].dropFirst(10).dropLast())) }
    }

    /// Where the description is: from its opening tag to the one that closes it.
    private static func notes(in text: String) -> Range<String.Index>? {
        guard let name = text.range(of: "data-test-selector=\"body-content\"", options: .backwards), let start = text.range(of: ">", range: name.upperBound..<text.endIndex) else { return nil }
        var depth = 1, at = start.upperBound
        while let next = text.range(of: #"</?div[ >]"#, options: .regularExpression, range: at..<text.endIndex) {
            depth += text[next].hasPrefix("</") ? -1 : 1
            if depth == 0 { return start.upperBound..<next.lowerBound }
            at = next.upperBound
        }
        return nil
    }

    /// As it was written before GitHub made a page of it, near enough.
    static func text(_ html: String) -> String {
        var text = html
        for (pattern, instead) in [
            (#"(?s)<(svg|style|script)\b.*?</\1>"#, ""), (#"<br\s*/?>\n?"#, "\n"), (#"<pre[^>]*>(<code[^>]*>)?"#, "\n```\n"), (#"(</code>)?</pre>"#, "\n```\n"),
            (#"\s*<li[^>]*>\s*"#, "\n- "), (#"</?[uo]l[^>]*>"#, "\n"), (#"<h[1-6][^>]*>"#, "\n## "), (#"</(p|h[1-6]|div|blockquote)>"#, "\n\n"),
            (#"</?(strong|b)>"#, "**"), (#"</?code[^>]*>"#, "`"), (#"</?[A-Za-z][^>]*>"#, ""), (#"[ \t]+\n"#, "\n"), (#"\n{3,}"#, "\n\n"),
        ] { text = text.replacingOccurrences(of: pattern, with: instead, options: .regularExpression) }
        return plain(text).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func plain(_ text: String) -> String {
        [("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'"), ("&nbsp;", " "), ("&amp;", "&")].reduce(text) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
    }
}
