import DuoLoaderCore
import SwiftUI

/// An app's icon as the Home Screen would show it.
struct AppIcon: View {
    @Environment(Library.self) private var library
    let app: ManagedApp
    var size: CGFloat = 40
    var body: some View {
        IconPicture(image: Pictures.image(app.look.icon.map { library.folders.icon($0) } ?? library.folders.originalIcon(of: app), side: size), name: app.name, size: size)
    }
}

struct IconPicture: View {
    let image: NSImage?
    let name: String
    var size: CGFloat = 40
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.2237, style: .continuous)
        Group {
            if let image { Image(nsImage: image).resizable().interpolation(.high).scaledToFill() }
            else {
                Text(name.first.map(String.init) ?? "").font(.system(size: size * 0.5, weight: .semibold, design: .rounded)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity, maxHeight: .infinity).background(Color(white: 0.6).gradient)
            }
        }
        .frame(width: size, height: size).clipShape(shape)
        .overlay(shape.strokeBorder(.primary.opacity(0.12), lineWidth: 0.5))
        .accessibilityHidden(true)
    }
}

/// Pictures already read, so that a list doesn't read them again for every change.
enum Pictures {
    private static var kept: [String: (Date, NSImage)] = [:]
    /// A large picture drawn small looks jagged, so it's made at the size it's shown, with twice the pixels for sharp screens.
    static func image(_ file: URL, side: CGFloat) -> NSImage? {
        guard let date = try? FileManager.default.attributesOfItem(atPath: file.path)[.modificationDate] as? Date else { return nil }
        let name = "\(file.path) \(Int(side))"
        if let (when, image) = kept[name], when == date { return image }
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: Int(side * 2)] as CFDictionary
        let made = CGImageSourceCreateWithURL(file as CFURL, nil).flatMap { CGImageSourceCreateThumbnailAtIndex($0, 0, options) }
        guard let image = made.map({ NSImage(cgImage: $0, size: NSSize(width: side, height: side)) }) ?? NSImage(contentsOf: file) else { return nil }
        kept[name] = (date, image)
        return image
    }
}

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

struct DeviceSymbol: View {
    let device: Device?
    var body: some View {
        Image(systemName: device?.isPad == true ? "ipad" : "iphone").font(.system(size: 24, weight: .light)).foregroundStyle(.secondary).frame(width: 34).accessibilityHidden(true)
    }
}

extension Line {
    var color: AnyShapeStyle { tone == .attention ? AnyShapeStyle(.orange) : tone == .news ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary) }
}

/// The buttons that go with a line. The first is the one to press.
struct ActButtons: View {
    @Environment(Keeper.self) private var keeper
    @Environment(Library.self) private var library
    let line: Line
    let app: ManagedApp
    var prominent = true
    var body: some View {
        ForEach(Array(line.actions.enumerated()), id: \.element) { index, act in
            let button = Button(act.title) { keeper.act(act, app.id, line.place) }.help(act == .update ? library.updateMeans(app) : "")
            if index == 0 && prominent { button.buttonStyle(.glassProminent) } else { button.buttonStyle(.glass) }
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
