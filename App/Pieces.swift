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
            if index == 0 && prominent { button.mainButton() } else { button.sideButton() }
        }
    }
}

/// Two arrows in a circle, which look for updates of one app, or of all of them, and turn meanwhile.
struct CheckButton: View {
    @Environment(Keeper.self) private var keeper
    var app: ManagedApp?
    var body: some View {
        Button { keeper.check(app?.id) } label: {
            Label(app.map { "Check \($0.name) for Updates" } ?? "Check All for Updates", systemImage: "arrow.triangle.2.circlepath").symbolEffect(.rotate, isActive: keeper.isChecking(app?.id))
        }.help(app.map { "Looks for a newer \($0.name) now" } ?? "Looks for updates of all your apps, and of DuoLoader, now")
    }
}

extension Date {
    var sinceChecked: String { timeIntervalSinceNow > -60 ? "Checked just now" : "Checked \(formatted(.relative(presentation: .named)))" }
}
