import AppKit
import SwiftUI

/// The colours to choose from. Each has a light and a dark side, and an icon of its own: tools/icon/make_icons.py has the same colours.
enum Shade: String, CaseIterable, Identifiable {
    case sunset, blue, violet, mint, graphite, dusk
    var id: Self { self }
    var name: String { rawValue.capitalized }
    static var chosen: Shade { UserDefaults.standard.string(forKey: "shade").flatMap(Shade.init) ?? .sunset }

    /// The upper and the lower colour of the icon.
    var top: Color { switch self { case .sunset: Color(hex: 0xFFB25E); case .blue: Color(hex: 0x36B0FF); case .violet: Color(hex: 0xB796FF); case .mint: Color(hex: 0x5FE3BD); case .graphite: Color(hex: 0xC9D0DB); case .dusk: Color(hex: 0xFF7A6B) } }
    var low: Color { switch self { case .sunset: Color(hex: 0xF03A70); case .blue: Color(hex: 0x1450F0); case .violet: Color(hex: 0x6531EE); case .mint: Color(hex: 0x07917F); case .graphite: Color(hex: 0x667182); case .dusk: Color(hex: 0x5A5CF0) } }
    /// White words are easy to read on it.
    var button: Color { switch self { case .sunset: Color(hex: 0xD92C5C); case .blue: Color(hex: 0x1261FF); case .violet: Color(hex: 0x7440F2); case .mint: Color(hex: 0x07806F); case .graphite: Color(hex: 0x4D5868); case .dusk: Color(hex: 0x8A45D6) } }
    /// For words and small marks, so it's lighter in the dark.
    var accent: Color {
        let dark = switch self { case .sunset: Color(hex: 0xFF8093); case .blue: Color(hex: 0x4FA2FF); case .violet: Color(hex: 0xAE92FF); case .mint: Color(hex: 0x4AD2B0); case .graphite: Color(hex: 0xB6C0CE); case .dusk: Color(hex: 0xBE92FF) }
        return Color(light: button, dark: dark)
    }

    // MARK: The icon in the Dock

    /// Sunset is the app's own icon, which macOS draws. For the others the app hands a picture to the Dock while it's open: macOS has no
    /// way for an app to change its icon in the Finder.
    func wear() { NSApp.applicationIconImage = self == .sunset ? nil : picture }

    /// With the room around it that macOS gives every icon.
    var picture: NSImage? {
        guard let icon = Bundle.main.image(forResource: "Dock-\(name)\(Self.iconsAreDark ? "-Dark" : "")") else { return nil }
        return NSImage(size: NSSize(width: 512, height: 512), flipped: false) { icon.draw(in: $0.insetBy(dx: 50, dy: 50)); return true }
    }

    /// Whether macOS draws icons dark at the moment. System Settings, Appearance has a choice of its own for that.
    private static var iconsAreDark: Bool {
        let look = UserDefaults.standard.string(forKey: "AppleIconAppearanceTheme") ?? ""
        return look.contains("Dark") || look.contains("Automatic") && NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    }
}

extension Color {
    init(hex: UInt32) { self.init(.sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255) }
    init(light: Color, dark: Color) {
        let (light, dark) = (NSColor(light), NSColor(dark))
        self.init(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light })
    }
}

extension EnvironmentValues { @Entry var shade = Shade.sunset }

/// Gives the chosen colour to everything inside.
struct Shaded<Content: View>: View {
    @AppStorage("shade") private var shade = Shade.sunset
    @ViewBuilder let content: Content
    var body: some View { content.environment(\.shade, shade).tint(shade.accent) }
}

extension View {
    /// The one button to press. White words can be read on its colour, by day and by night.
    func mainButton() -> some View { modifier(MainButton()) }
}
extension View {
    /// Every other button is clear glass. The app's tint would colour it like the main one.
    func sideButton() -> some View { buttonStyle(.glass).tint(nil as Color?) }
}
private struct MainButton: ViewModifier {
    @Environment(\.shade) private var shade
    func body(content: Content) -> some View { content.buttonStyle(.glassProminent).tint(shade.button) }
}

/// A little of the colour at the top of a page, like light from above.
struct Glow: View {
    @Environment(\.shade) private var shade
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        EllipticalGradient(colors: [shade.top.opacity(scheme == .dark ? 0.34 : 0.42), shade.top.opacity(0)], center: .top, startRadiusFraction: 0, endRadiusFraction: 0.75)
            .frame(height: 420).frame(maxHeight: .infinity, alignment: .top).ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// The colours side by side, to click on.
struct ShadePicker: View {
    @AppStorage("shade") private var stored = Shade.sunset
    @Environment(\.shade) private var shade
    var body: some View {
        HStack(spacing: 10) {
            ForEach(Shade.allCases) { one in
                Button { stored = one; one.wear() } label: { Swatch(shade: one, isChosen: one == shade) }
                    .buttonStyle(.plain).help(one.name).accessibilityLabel(one.name).accessibilityAddTraits(one == shade ? .isSelected : [])
            }
        }
        .id(shade) // the ring stayed where it was without this
    }
}

private struct Swatch: View {
    let shade: Shade, isChosen: Bool
    var body: some View {
        Circle().fill(LinearGradient(colors: [shade.top, shade.low], startPoint: .top, endPoint: .bottom)).frame(width: 20, height: 20)
            .overlay { Circle().strokeBorder(.primary.opacity(0.15), lineWidth: 0.5) }
            .padding(3).overlay { Circle().strokeBorder(isChosen ? AnyShapeStyle(shade.accent) : AnyShapeStyle(.clear), lineWidth: 2) }
    }
}

/// The chosen row of the sidebar in the colour. macOS would draw it in the Mac's own accent colour, whatever the app's tint is.
struct ChosenRow: View {
    @Environment(\.shade) private var shade
    @Environment(\.appearsActive) private var isActive
    let isChosen: Bool
    var body: some View {
        RoundedRectangle(cornerRadius: 9, style: .continuous)
            .fill(!isChosen ? AnyShapeStyle(.clear) : isActive ? AnyShapeStyle(shade.button) : AnyShapeStyle(.primary.opacity(0.1)))
            .padding(.horizontal, 10)
    }
}

/// Put behind a row, this asks the list around it not to draw a selection of its own.
struct NoSelectionOfItsOwn: NSViewRepresentable {
    final class Finder: NSView {
        override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); quiet() }
        func quiet() {
            var above = superview
            while let one = above, !(one is NSTableView) { above = one.superview }
            if let list = above as? NSTableView, list.selectionHighlightStyle != .none { list.selectionHighlightStyle = .none }
        }
    }
    func makeNSView(context: Context) -> Finder { Finder() }
    func updateNSView(_ view: Finder, context: Context) { DispatchQueue.main.async { view.quiet() } }
}
