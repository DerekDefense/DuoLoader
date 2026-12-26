import SwiftUI

// DuoSign uses this file and Shade.swift too, so that both apps look the same.

/// A group of rows, like the ones in System Settings.
struct Card<Content: View>: View {
    var title: String?
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title { Text(title).font(.headline).padding(.leading, 4).accessibilityAddTraits(.isHeader) }
            VStack(alignment: .leading, spacing: 0) {
                Group(subviews: content) { rows in
                    ForEach(rows) { row in
                        row.padding(.horizontal, 14).padding(.vertical, 11).frame(maxWidth: .infinity, alignment: .leading)
                        if row.id != rows.last?.id { Divider().padding(.leading, 14) }
                    }
                }
            }
            .background(.quinary.opacity(0.6), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }
}

/// Release notes, as plain text with GitHub's simplest formatting. Pictures in them are left out, because loading one would connect to somewhere else.
enum Notes {
    static func read(_ text: String) -> AttributedString {
        var text = text.replacingOccurrences(of: "\r\n", with: "\n")
        for (pattern, instead) in [(#"(?s)<!--.*?-->"#, ""), (#"!\[[^\]]*\]\([^)]*\)"#, ""), (#"</?[A-Za-z][^>]*>"#, "")] { text = text.replacingOccurrences(of: pattern, with: instead, options: .regularExpression) }
        var all = AttributedString(), wasEmpty = true
        for line in text.split(separator: "\n", omittingEmptySubsequences: false).map({ $0.trimmingCharacters(in: .whitespaces) }) {
            if line.isEmpty { if !wasEmpty { all += AttributedString("\n") }; wasEmpty = true; continue }
            wasEmpty = false
            let heading = line.hasPrefix("#"), bullet = ["- ", "* ", "+ "].contains { line.hasPrefix($0) }
            let words = heading ? line.drop { $0 == "#" }.trimmingCharacters(in: .whitespaces) : bullet ? String(line.dropFirst(2)) : line
            var part = (try? AttributedString(markdown: words, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(words)
            if heading { part.font = .body.bold() }
            all += AttributedString(bullet ? "•  " : "") + part + AttributedString("\n")
        }
        while all.characters.last == "\n" { all.characters.removeLast() }
        return all
    }
}
