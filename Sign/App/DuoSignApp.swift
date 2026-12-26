import DuoSignCore
import SwiftUI

@main struct DuoSignApp: App {
    @State private var desk = Desk(folder: URL.applicationSupportDirectory.appending(path: "DuoSign"), finger: finger)
    var body: some Scene {
        Window("DuoSign", id: "main") {
            Shaded { MainWindow() }.environment(desk).task { await desk.start() }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in Clipboard.forgetSecret() }
        }
        .defaultSize(width: 640, height: 760)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(after: .toolbar) { Button("Look for Releases") { Task { await desk.look() } }.keyboardShortcut("r") }
            CommandGroup(replacing: .help) { Link("DuoSign Help", destination: URL(string: "https://github.com/DerekDefense/DuoLoader/blob/main/docs/development.md#publishing-a-release")!) }
        }
    }
}

#if PRETEND_FINGER
private let finger = PretendFinger()
#else
private let finger = TouchID()
#endif

/// First the few things that are needed once. After that, what waits to be signed.
struct MainWindow: View {
    @Environment(Desk.self) private var desk
    @AppStorage("isSetUp") private var isSetUp = false

    var body: some View {
        ScrollView {
            Group { if isSetUp && desk.publicHalf != nil { Releases() } else { SetUp { isSetUp = true } } }
                .padding(28).frame(maxWidth: 580).frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(minWidth: 560, minHeight: 600).background { Glow() }
        .toolbar(removing: .title).toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .animation(.default, value: isSetUp)
    }
}

/// What went wrong, below the thing that it's about.
struct TroubleWords: View {
    let trouble: Trouble
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Label(trouble.title, systemImage: "exclamationmark.triangle.fill").fontWeight(.medium).foregroundStyle(.orange)
            if !trouble.detail.isEmpty { Text(trouble.detail).font(.callout).foregroundStyle(.secondary) }
        }
        .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
    }
}

/// The clipboard. What is secret stays on this Mac, isn't kept by clipboard managers, and is gone afterwards.
enum Clipboard {
    static func copy(_ text: String) { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(text, forType: .string) }
    private static var secret: Int?
    static func forgetSecret() { if let secret { forget(secret) } }
    static func copySecret(_ text: String) -> Int {
        let board = NSPasteboard.general
        board.prepareForNewContents(with: .currentHostOnly)
        board.setString(text, forType: .string)
        board.setString("", forType: NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"))
        secret = board.changeCount
        return board.changeCount
    }
    static func forget(_ count: Int) { if NSPasteboard.general.changeCount == count { NSPasteboard.general.clearContents() } }
    static var text: String { NSPasteboard.general.string(forType: .string) ?? "" }
}
