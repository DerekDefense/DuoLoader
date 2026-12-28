import DuoLoaderCore
import SwiftUI
import UniformTypeIdentifiers

struct MainWindow: View {
    @Environment(Keeper.self) private var keeper
    @Environment(Library.self) private var library
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        @Bindable var keeper = keeper
        Group {
            if library.apps.isEmpty { VStack(spacing: 0) { AddView(isFirst: true); FirstNotice() }.frame(minWidth: 640, minHeight: 560).background { Glow() }.toolbar(removing: .title).toolbarBackgroundVisibility(.hidden, for: .windowToolbar) } else { browser }
        }
        .onAppear {
            keeper.openMainWindow = { openWindow(id: "main") }
            NSApp.setActivationPolicy(.regular)
        }
        .onChange(of: library.apps.map(\.id), initial: true) { if library.app(keeper.selection) == nil { keeper.selection = library.apps.first?.id } }
        .sheet(isPresented: Binding { keeper.isAdding && !library.apps.isEmpty } set: { keeper.isAdding = $0 }) { AddView(isFirst: false).frame(width: 520) }
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first(where: { $0.isFileURL }) else { return false }
            keeper.add(url)
            return true
        }
        .onOpenURL { if $0.isFileURL { keeper.add($0) } }
    }

    private var browser: some View {
        @Bindable var keeper = keeper
        return NavigationSplitView {
            List(library.apps, selection: $keeper.selection) { app in
                AppRow(app: app, isSelected: app.id == keeper.selection).tag(app.id).listRowBackground(ChosenRow(isChosen: app.id == keeper.selection))
                    .contextMenu { if case .github = app.source { CheckButton(app: app) } }
            }
            .modifier(SidebarNotice())
            .navigationSplitViewColumnWidth(min: 250, ideal: 260, max: 320)     // less has no room for the buttons at the top
            .toolbar { CheckButton(); Button("Add App", systemImage: "plus") { keeper.isAdding = true }.help("Add an app from GitHub or this Mac") }
        } detail: {
            if let app = library.app(keeper.selection) { AppPage(app: app).id(app.id) } else { ContentUnavailableView("No App Selected", systemImage: "app.dashed") }
        }
        .frame(minWidth: 760, minHeight: 480)
    }
}

struct AppRow: View {
    @Environment(Library.self) private var library
    let app: ManagedApp
    /// Coloured words can't be read on the selection's colour. The page beside it has them.
    let isSelected: Bool
    @Environment(\.appearsActive) private var isActive
    var body: some View {
        let line = library.line(for: app)
        HStack(spacing: 10) {
            AppIcon(app: app, size: 38)
            VStack(alignment: .leading, spacing: 1) {
                Text(app.name).fontWeight(.medium).lineLimit(1)
                Text(line.text).font(.callout).foregroundStyle(isSelected ? AnyShapeStyle(isActive ? Color.white : Color.primary) : line.color).lineLimit(2)
            }
        }
        .foregroundStyle(isSelected && isActive ? Color.white : Color.primary)
        .padding(.vertical, 4).background { NoSelectionOfItsOwn() }
        .accessibilityElement(children: .combine)
    }
}
