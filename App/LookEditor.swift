import DuoLoaderCore
import SwiftUI
import UniformTypeIdentifiers

/// Gives an app its own name and icon, and shows them as the Home Screen will.
struct LookEditor: View {
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    let app: ManagedApp
    @State private var name = ""
    @State private var picture: NSImage?
    /// Something behind the picture shows through.
    private var hasHoles: Bool { picture?.representations.contains { $0.hasAlpha } == true }
    /// The same picture with fewer pixels, for the preview.
    @State private var small: NSImage?
    @State private var pictureFile: String?
    @State private var zoom = 1.0
    @State private var spot = CGSize.zero
    @State private var backdrop = Color.white
    @State private var isChoosing = false
    @State private var isOver = false
    @State private var dragged: CGSize?
    @State private var pinched: Double?
    private let side: CGFloat = 220

    var body: some View {
        VStack(spacing: 20) {
            HStack(alignment: .top, spacing: 28) {
                VStack(spacing: 14) { canvas; tools }.frame(width: side)
                HomeScreen(name: shownName) { finished(60) }
            }
            TextField("Name", text: $name, prompt: Text(app.originalName)).textFieldStyle(.roundedBorder).controlSize(.large)
            Text(note).font(.callout).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Use Original") { name = ""; picture = nil; pictureFile = nil }.disabled(name.isEmpty && picture == nil)
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save", action: save).keyboardShortcut(.defaultAction)
            }.controlSize(.large)
        }
        .padding(24).frame(width: 540)
        .fileImporter(isPresented: $isChoosing, allowedContentTypes: [.image]) { if let url = try? $0.get() { take(NSImage(contentsOf: url)) } }
        .onAppear(perform: load)
        .onChange(of: picture) { small = picture.flatMap { Self.png($0, most: 240) }.flatMap(NSImage.init(data:)) }
    }

    private var shownName: String { let own = name.trimmingCharacters(in: .whitespaces); return own.isEmpty ? app.originalName : own }
    private var note: String {
        let names = app.copies.filter { $0.build != nil }.compactMap { library.device($0.device)?.name }
        return names.isEmpty ? "Goes on with the app." : "Saving puts it on \(names.formatted(.list(type: .and))). Your data stays, and so does this look when the app is updated."
    }

    // MARK: Placing the picture

    private var canvas: some View {
        finished(side)
            .shadow(color: .black.opacity(0.15), radius: 8, y: 3)
            .overlay { if isOver { RoundedRectangle(cornerRadius: side * 0.2237, style: .continuous).strokeBorder(.tint, lineWidth: 3) } }
            .contentShape(.rect)
            .gesture(DragGesture().onChanged { drag in
                guard picture != nil else { return }
                let from = dragged ?? spot; dragged = from
                spot = kept(CGSize(width: from.width + drag.translation.width / side, height: from.height + drag.translation.height / side))
            }.onEnded { _ in dragged = nil })
            .simultaneousGesture(MagnifyGesture().onChanged { pinch in
                guard picture != nil else { return }
                let from = pinched ?? zoom; pinched = from
                zoom = min(4, max(0.4, from * pinch.magnification)); spot = kept(spot)
            }.onEnded { _ in pinched = nil })
            .dropDestination(for: Data.self) { items, _ in items.first.map { take(NSImage(data: $0)) } ?? false } isTargeted: { isOver = $0 }
            .onTapGesture { if picture == nil { isChoosing = true } }
            .help(picture == nil ? "Choose a picture, or drop one here" : "Drag to move the picture")
            .accessibilityLabel("Icon")
    }

    private var tools: some View {
        VStack(spacing: 12) {
            if picture != nil {
                HStack(spacing: 10) {
                    Image(systemName: "photo").imageScale(.small)
                    Slider(value: Binding { zoom } set: { zoom = $0; spot = kept(spot) }, in: 0.4...4) { Text("Size") }.labelsHidden()
                    Image(systemName: "photo").imageScale(.large)
                }.foregroundStyle(.secondary)
                if zoom < 1 || hasHoles { ColorPicker("Behind the picture", selection: $backdrop, supportsOpacity: false) }
            }
            HStack {
                Button(picture == nil ? "Choose Picture…" : "Change Picture…") { isChoosing = true }
                PasteButton(supportedContentTypes: [.image]) { items in
                    _ = items.first?.loadDataRepresentation(for: .image) { data, _ in Task { @MainActor in _ = take(data.flatMap(NSImage.init(data:))) } }
                }.labelStyle(.iconOnly)
            }
        }
    }

    /// The picture's size against the square, when it's as small as it can be and still fills it.
    private var fill: CGSize {
        guard let size = picture?.size, size.width > 0, size.height > 0 else { return CGSize(width: 1, height: 1) }
        let least = min(size.width, size.height)
        return CGSize(width: size.width / least, height: size.height / least)
    }
    /// A large picture always covers the square, and a small one stays inside it.
    private func kept(_ spot: CGSize) -> CGSize {
        let x = abs(fill.width * zoom - 1) / 2, y = abs(fill.height * zoom - 1) / 2
        return CGSize(width: min(x, max(-x, spot.width)), height: min(y, max(-y, spot.height)))
    }

    @ViewBuilder private func finished(_ side: CGFloat) -> some View {
        if picture != nil { square(side).clipShape(RoundedRectangle(cornerRadius: side * 0.2237, style: .continuous)) }
        else { IconPicture(image: Pictures.image(library.folders.originalIcon(of: app), side: side), name: app.originalName, size: side) }
    }
    private func square(_ side: CGFloat) -> some View {
        ZStack {
            backdrop
            if let picture = side < 100 ? small ?? picture : picture {
                Image(nsImage: picture).resizable().interpolation(.high)
                    .frame(width: side * fill.width * zoom, height: side * fill.height * zoom)
                    .offset(x: spot.width * side, y: spot.height * side)
            }
        }.frame(width: side, height: side).clipped()
    }

    @discardableResult private func take(_ image: NSImage?) -> Bool {
        guard let image, image.size.width > 0 else { return false }
        picture = image; pictureFile = nil; zoom = 1; spot = .zero
        return true
    }

    // MARK: Keeping it

    private func load() {
        name = app.look.name ?? ""
        guard let placing = app.look.placing, let image = NSImage(contentsOf: library.folders.icon(placing.picture)) else { return }
        picture = image; pictureFile = placing.picture; zoom = placing.zoom; spot = CGSize(width: placing.x, height: placing.y)
        if placing.backdrop.count == 3 { backdrop = Color(.sRGB, red: placing.backdrop[0], green: placing.backdrop[1], blue: placing.backdrop[2]) }
    }

    private func save() {
        let own = name.trimmingCharacters(in: .whitespacesAndNewlines)
        var look = Look(name: own.isEmpty || own == app.originalName ? nil : own)
        if let picture {
            let color = NSColor(backdrop).usingColorSpace(.sRGB) ?? .white
            let placing = Placing(picture: pictureFile ?? "picture-\(UUID().uuidString).png", zoom: zoom, x: spot.width, y: spot.height, backdrop: [color.redComponent, color.greenComponent, color.blueComponent])
            if pictureFile == nil, let data = Self.png(picture, most: 2048) { try? data.write(to: library.folders.icon(placing.picture)) }
            if let had = app.look.placing, had == placing { look.icon = app.look.icon } else {
                let renderer = ImageRenderer(content: square(1024))
                renderer.scale = 1; renderer.isOpaque = true
                let file = "icon-\(UUID().uuidString).png"
                if let image = renderer.cgImage, let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) { try? data.write(to: library.folders.icon(file)); look.icon = file }
            }
            look.placing = placing
        }
        library.set(look: look, for: app.id)
        dismiss()
    }

    private static func png(_ image: NSImage, most: CGFloat) -> Data? {
        guard let whole = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let scale = min(1, most / CGFloat(max(whole.width, whole.height))), width = Int(CGFloat(whole.width) * scale), height = Int(CGFloat(whole.height) * scale)
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.interpolationQuality = .high
        context.draw(whole, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage().flatMap { NSBitmapImageRep(cgImage: $0).representation(using: .png, properties: [:]) }
    }
}

/// A corner of a Home Screen, with this app among others.
private struct HomeScreen<Icon: View>: View {
    let name: String
    @ViewBuilder let icon: Icon
    var body: some View {
        let grid = Array(repeating: GridItem(.fixed(60), spacing: 12), count: 3)
        LazyVGrid(columns: grid, spacing: 14) {
            ForEach(0..<9) { spot in
                VStack(spacing: 5) {
                    if spot == 4 {
                        icon
                        Text(name).font(.system(size: 11, weight: .medium)).foregroundStyle(.white).lineLimit(1).frame(width: 70)
                    } else {
                        RoundedRectangle(cornerRadius: 60 * 0.2237, style: .continuous).fill(.white.opacity(0.22)).frame(width: 60, height: 60)
                        Capsule().fill(.white.opacity(0.22)).frame(width: 34, height: 6).frame(height: 14)
                    }
                }
            }
        }
        .padding(18)
        .background(LinearGradient(colors: [Color(red: 0.36, green: 0.55, blue: 0.86), Color(red: 0.55, green: 0.42, blue: 0.75), Color(red: 0.88, green: 0.56, blue: 0.52)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .accessibilityElement(children: .ignore).accessibilityLabel("On the Home Screen: \(name)")
    }
}
