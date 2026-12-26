import DuoLoaderCore
import SwiftUI

/// The menu bar's window: only what is new, under way or waiting, each with the one thing to do about it.
struct MenuPanel: View {
    @Environment(Keeper.self) private var keeper
    @Environment(Library.self) private var library
    @Environment(Updater.self) private var updater

    var body: some View {
        let apps = library.newsworthy, updates = apps.filter { library.canUpdate($0) }
        VStack(alignment: .leading, spacing: 0) {
            if updater.isWorthShowing { UpdateNotice().padding(14); if !apps.isEmpty { Divider() } }
            if apps.isEmpty { if !updater.isWorthShowing { quiet } } else {
                if apps.count <= 5 { rows(apps) } else { ScrollView { rows(apps) }.frame(height: 440) }
            }
            if updates.count > 1 {
                Button("Update All") { library.updateAll() }.mainButton().controlSize(.large).frame(maxWidth: .infinity).padding(.bottom, 12)
            }
            Divider()
            HStack {
                Button("Open DuoLoader") { keeper.show(); dismissPanel() }.sideButton()
                Spacer()
                if library.checking { ProgressView().controlSize(.small) }
                Menu("More", systemImage: "ellipsis") {
                    Button("Check for New Builds") { Task { await library.check() } }
                    Button("Check for Updates…") { dismissPanel(); keeper.checkForUpdates() }
                    SettingsLink { Text("Settings…") }
                    Divider()
                    Button("Quit DuoLoader") { NSApp.terminate(nil) }
                }.menuIndicator(.hidden).labelStyle(.iconOnly).sideButton().fixedSize()
            }.padding(12)
        }
        .frame(width: 340).fixedSize(horizontal: false, vertical: true)
        .background(.regularMaterial)
        .onAppear { keeper.panel(isOpen: true); Task { await library.lookForDevices() } }
        .onDisappear { keeper.panel(isOpen: false) }
    }

    private var quiet: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(library.apps.isEmpty ? "No apps yet" : "Everything is up to date").font(.headline)
            if let trouble = library.checkTrouble { Text(trouble.words(device: "", kind: "", app: "").title).foregroundStyle(.secondary) }
            else if let last = library.lastCheck, !library.apps.isEmpty { Text("Checked \(last.formatted(.relative(presentation: .named)))").foregroundStyle(.secondary) }
        }.padding(16)
    }

    private func rows(_ apps: [ManagedApp]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(apps) { app in
                PanelRow(app: app)
                if app.id != apps.last?.id { Divider().padding(.leading, 66) }
            }
        }.padding(.vertical, 4)
    }

    private func dismissPanel() { NSApp.windows.first { $0.className.contains("MenuBarExtra") }?.close() }
}

private struct PanelRow: View {
    @Environment(Keeper.self) private var keeper
    @Environment(Library.self) private var library
    let app: ManagedApp
    var body: some View {
        let line = library.line(for: app)
        // What is waiting behind the main thing, so that it can be seen and cancelled here too.
        let waiting = app.copies.filter { $0.want != nil && $0.trouble?.passes != false && library.canCancel(Place(app: app.id, device: $0.device)) }
        HStack(alignment: .top, spacing: 12) {
            AppIcon(app: app, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(app.name).font(.headline).lineLimit(1)
                Text(line.text).foregroundStyle(line.tone == .attention ? AnyShapeStyle(.orange) : AnyShapeStyle(.primary)).fixedSize(horizontal: false, vertical: true)
                if let detail = line.detail, line.tone != .waiting { Text(detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
                if !line.actions.isEmpty, line.actions != [.update] { HStack { ActButtons(line: line, app: app) }.padding(.top, 6) }
                ForEach(waiting, id: \.device) { copy in
                    let place = Place(app: app.id, device: copy.device)
                    VStack(alignment: .leading, spacing: 2) {
                        if line.place != place { Text(library.sentence(for: copy, of: app)).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).padding(.top, 4) }
                        Button("Cancel") { library.cancel(place) }.buttonStyle(.link).font(.callout)
                    }
                }
            }
            Spacer(minLength: 0)
            if line.actions == [.update] { ActButtons(line: line, app: app) }
            else if line.tone == .busy { ProgressView().controlSize(.small).padding(.top, 4) }
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .contentShape(.rect)
        .onTapGesture { keeper.show(app.id) }
    }
}
