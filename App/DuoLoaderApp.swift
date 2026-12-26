import DuoLoaderCore
import SwiftUI

@main struct DuoLoaderApp: App {
    @NSApplicationDelegateAdaptor(Keeper.self) private var keeper

    var body: some Scene {
        Window("DuoLoader", id: "main") {
            Shaded { MainWindow() }.environment(keeper).environment(keeper.library).environment(keeper.updater)
        }
        .defaultSize(width: 900, height: 680)
        .windowResizability(.contentMinSize)
        .commands { MainCommands(keeper: keeper) }

        MenuBarExtra {
            Shaded { MenuPanel() }.environment(keeper).environment(keeper.library).environment(keeper.updater)
        } label: {
            MenuBarIcon(library: keeper.library, updater: keeper.updater)
        }
        .menuBarExtraStyle(.window)

        SwiftUI.Settings {
            Shaded { SettingsView() }.environment(keeper).environment(keeper.library).environment(keeper.updater)
        }
    }
}

struct MainCommands: Commands {
    let keeper: Keeper
    var body: some Commands {
        CommandGroup(after: .appInfo) {
            Button("Check for Updates…") { keeper.checkForUpdates() }
        }
        CommandGroup(replacing: .newItem) {
            Button("Add App…") { keeper.show(adding: true) }.keyboardShortcut("n")
        }
        CommandMenu("Apps") {
            Button("Check for New Builds") { Task { await keeper.library.check() } }.keyboardShortcut("r")
            Button("Update All") { keeper.library.updateAll() }.keyboardShortcut("u")
                .disabled(!keeper.library.apps.contains { keeper.library.canUpdate($0) })
        }
        CommandGroup(replacing: .help) {
            Link("DuoLoader Help", destination: URL(string: "https://github.com/derekdefense/duoloader#readme")!)
        }
    }
}

/// Filled in when there is something to click.
struct MenuBarIcon: View {
    let library: Library, updater: Updater
    var body: some View {
        let lines = library.newsworthy.map { library.line(for: $0) }
        let name = lines.contains { $0.tone == .attention } ? "exclamationmark.app.fill" : lines.contains { $0.tone == .news } || updater.offer != nil ? "arrow.down.app.fill" : "arrow.down.app"
        Image(systemName: NSImage(systemSymbolName: name, accessibilityDescription: nil) == nil ? "arrow.down.app.fill" : name)
            .accessibilityLabel(lines.first.map { "DuoLoader: \($0.text)" } ?? (updater.offer == nil ? "DuoLoader" : updater.words.title))
    }
}
