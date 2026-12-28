import DuoLoaderCore
import SwiftUI

/// Everything about one app: what matters now at the top, and the rest below for whoever wants it.
struct AppPage: View {
    @Environment(Keeper.self) private var keeper
    @Environment(Library.self) private var library
    let app: ManagedApp
    @State private var isDressing = false
    @State private var isPickingVersion = false
    @State private var isForgetting = false
    @State private var showsAllNotes = false

    var body: some View {
        @Bindable var keeper = keeper
        let line = library.line(for: app)
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                header(line)
                devices(line)
                notes
                updates
                if !app.history.isEmpty { history }
            }
            .frame(maxWidth: 620).padding(.horizontal, 28).padding(.top, 8).padding(.bottom, 28).frame(maxWidth: .infinity)
        }
        .background { Glow() }
        .navigationTitle(app.name).toolbar(removing: .title)
        .toolbar {
            ToolbarSpacer(.flexible)
            ToolbarItem(placement: .primaryAction) { Menu("More", systemImage: "ellipsis") {
                Button("Name and Icon…", systemImage: "paintbrush") { isDressing = true }
                if case .github = app.source { Button("Choose Another Version…", systemImage: "clock.arrow.circlepath") { isPickingVersion = true } }
                if library.canUpdate(app) { Button("Skip \(library.name(of: app.latest, in: app))", systemImage: "forward") { library.skip(app.id) } }
                Divider()
                Button("Remove from DuoLoader…", systemImage: "trash", role: .destructive) { isForgetting = true }
            }.menuIndicator(.hidden) }
        }
        .sheet(isPresented: $isDressing) { LookEditor(app: app) }
        .sheet(isPresented: $isPickingVersion) { VersionPicker(app: app) }
        .sheet(isPresented: Binding { keeper.choosingFile == app.id } set: { if !$0 { keeper.choosingFile = nil } }) { FilePicker(app: app) }
        .alert("Remove \(app.name) from DuoLoader?", isPresented: $isForgetting) {
            Button("Remove", role: .destructive) { library.forget(app.id) }
            Button("Cancel", role: .cancel) {}
        } message: { Text("It stays on your devices, but it won’t be updated or renewed any more.") }
        .alert(eraseTitle, isPresented: Binding { keeper.reviewing?.app == app.id } set: { if !$0 { keeper.reviewing = nil } }, presenting: keeper.reviewing) { place in
            Button("Keep My Data", role: .cancel) { library.declineErasing(place) }
            if library.reachable.contains(place.device) { Button("Erase and Install", role: .destructive) { library.allowErasing(place) } }
        } message: { place in
            let name = library.device(place.device)?.name ?? "the device"
            Text("The copy there was signed by a different account, so iOS won’t update it. DuoLoader would have to delete it first, and everything \(app.name) has saved on \(name) would be lost. This can’t be undone."
                 + (library.reachable.contains(place.device) ? "" : "\n\n\(name) isn’t nearby, so this has to wait until it’s back."))
        }
    }

    private var eraseTitle: String { "Erase what \(app.name) saved on \(keeper.reviewing.flatMap { library.device($0.device)?.name } ?? "this device")?" }

    // MARK: The top

    private func header(_ line: Line) -> some View {
        HStack(alignment: .top, spacing: 20) {
            Button { isDressing = true } label: { AppIcon(app: app, size: 112).shadow(color: .black.opacity(0.12), radius: 8, y: 3) }
                .buttonStyle(.plain).help("Change the name and icon").accessibilityLabel("Name and Icon")
            VStack(alignment: .leading, spacing: 4) {
                Text(app.name).font(.largeTitle.bold()).lineLimit(2)
                Text(line.text).font(.title3).foregroundStyle(line.tone == .attention ? AnyShapeStyle(.orange) : AnyShapeStyle(.primary))
                if let detail = line.detail, line.tone != .fine || line.place == nil { Text(detail).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).textSelection(.enabled) }
                if !line.actions.isEmpty { HStack { ActButtons(line: line, app: app) }.controlSize(.large).padding(.top, 8) }
                if case .github = app.source { checked.padding(.top, 6) }
            }
            .padding(.top, 4)
        }
        .animation(.default, value: line)
    }

    /// The button that looks for a newer build of this app now, and what the last look said.
    private var checked: some View {
        HStack(spacing: 7) {
            CheckButton(app: app).labelStyle(.iconOnly).sideButton().buttonBorderShape(.circle).controlSize(.small)
            TimelineView(.everyMinute) { _ in
                let trouble = library.checkTrouble?.words(device: "", kind: "", app: app.name)
                Text(keeper.isChecking(app.id) ? "Checking…" : trouble?.title ?? app.checked?.sinceChecked ?? "Not checked yet").help(trouble?.detail ?? "")
            }.font(.callout).foregroundStyle(.secondary)
        }
    }

    // MARK: Devices

    private func devices(_ main: Line) -> some View {
        Card(title: "Devices") {
            ForEach(app.copies, id: \.device) { copy in DeviceRow(app: app, copy: copy, main: main) }
            let others = library.devices.filter { device in !app.copies.contains { $0.device == device.id } }
            if !others.isEmpty || app.copies.isEmpty {
                ForEach(others) { device in
                    HStack(spacing: 10) {
                        DeviceSymbol(device: device)
                        Text(device.name).foregroundStyle(.secondary)
                        Spacer()
                        Button("Install") { library.add(device.id, to: app.id) }.sideButton().help("Installs \(library.name(of: app.latest, in: app)) on \(device.name) and keeps it up to date")
                    }
                }
                if others.isEmpty { Text("Connect an iPhone or iPad to this Mac.").foregroundStyle(.secondary) }
            }
        }
    }

    // MARK: The rest

    @ViewBuilder private var notes: some View {
        if let text = app.latest.notes?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
            let read = Notes.read(text), isLong = text.count > 420 || text.split(separator: "\n").count > 7
            Card(title: "What’s New in \(library.name(of: app.latest, in: app))") {
                VStack(alignment: .leading, spacing: 6) {
                    Text(read).lineLimit(isLong && !showsAllNotes ? 6 : nil).lineSpacing(2).textSelection(.enabled)
                    if isLong { Button(showsAllNotes ? "Less" : "More") { withAnimation { showsAllNotes.toggle() } }.buttonStyle(.link).foregroundStyle(.tint) }
                }
            }
        }
    }

    private var updates: some View {
        Card(title: "Updates") {
            Row("Comes from") {
                switch app.source {
                case .github(let owner, let name): Link("\(owner)/\(name)", destination: URL(string: "https://github.com/\(owner)/\(name)")!).foregroundStyle(.tint)
                case .folder(let path): Button(app.source.title) { NSWorkspace.shared.open(URL(fileURLWithPath: path)) }.buttonStyle(.link).foregroundStyle(.tint).help(path)
                case .file: Text("A file you chose")
                }
            }
            if case .file = app.source {} else {
                Row("When there’s a newer build") { Picker("When there’s a newer build", selection: Binding { app.policy } set: { library.set(policy: $0, for: app.id) }) {
                    Text("Tell me").tag(Policy.tell)
                    Text("Have it ready to install").tag(Policy.ready)
                    Text("Install it by itself").tag(Policy.install)
                }.labelsHidden().fixedSize() }
            }
            if case .github = app.source {
                Toggle("Include prereleases", isOn: Binding { app.prereleases } set: { library.set(prereleases: $0, for: app.id) }).toggleStyle(TrailingSwitch())
            }
        }
    }

    private var history: some View {
        Card(title: "Recently") {
            ForEach(app.history.prefix(4)) { event in
                HStack {
                    Text(event.text)
                    Spacer()
                    Text(event.date, format: .relative(presentation: .named)).foregroundStyle(.secondary)
                }
            }
        }
    }
}

/// A name on the left and what belongs to it on the right.
struct Row<Content: View>: View {
    let title: String
    let content: Content
    init(_ title: String, @ViewBuilder content: () -> Content) { self.title = title; self.content = content() }
    var body: some View { HStack { Text(title); Spacer(minLength: 12); content } }
}

struct TrailingSwitch: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack { configuration.label; Spacer(); Toggle("", isOn: configuration.$isOn).toggleStyle(.switch).labelsHidden().controlSize(.small) }
    }
}

struct DeviceRow: View {
    @Environment(Keeper.self) private var keeper
    @Environment(Library.self) private var library
    let app: ManagedApp
    let copy: Copy
    /// What the top of the page says. It isn't explained again here.
    let main: Line
    @State private var showsTechnical = false

    var body: some View {
        let place = Place(app: app.id, device: copy.device), device = library.device(copy.device), line = library.line(for: copy, of: app)
        let isAbove = main.tone != .busy && (main.text == line.text || line.actions == [.trusted]) && (main.place == place || main.actions == [.tryAgain] || main.actions == [.trusted] || copy.trouble?.isAboutMac == true)
        HStack(alignment: .center, spacing: 10) {
            DeviceSymbol(device: device)
            VStack(alignment: .leading, spacing: 2) {
                Text(device?.name ?? "A device")
                Text(line.text).foregroundStyle(line.color).contentTransition(.opacity)
                if let detail = line.detail, !isAbove { Text(detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
                if let technical = copy.trouble?.technical, copy.trouble?.kind == .unknown {
                    DisclosureGroup("Details", isExpanded: $showsTechnical) { Text(technical).font(.caption.monospaced()).textSelection(.enabled) }.font(.callout).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            if case .downloading(let part) = library.activity[place], part > 0 { ProgressView(value: part).progressViewStyle(.circular).controlSize(.small) }
            else if library.activity[place] != nil { ProgressView().controlSize(.small) }
            else if !isAbove { ActButtons(line: line, app: app, prominent: false) }
            if library.canCancel(place) {
                Button("Cancel", systemImage: "xmark.circle.fill") { library.cancel(place) }.labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(.tertiary).imageScale(.large)
                    .help("Cancel this for \(device?.name ?? "this device")")
            }
        }
        .contentShape(.rect)
        .contextMenu {
            if copy.build != nil, copy.want?.reason != .renew { Button("Renew Signing Now") { library.renew(place) } }
            Button("Stop Updating on This Device") { library.leaveAsIs(place) }
        }
        .animation(.default, value: line)
    }
}

/// Any release, for going back or trying a prerelease.
struct VersionPicker: View {
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    let app: ManagedApp
    @State private var releases: [Release]?
    @State private var trouble: Trouble?
    @State private var chosen: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Choose a Version of \(app.name)").font(.title2.bold())
            Group {
                if let trouble { ContentUnavailableView(trouble.wordsWhileAdding().title, systemImage: "wifi.exclamationmark", description: Text(trouble.wordsWhileAdding().detail)) }
                else if let releases {
                    List(releases.flatMap { release in release.files.map { (release, $0) } }, id: \.1.id, selection: $chosen) { release, file in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(release.title)
                                Text(release.files.count > 1 ? file.file : release.date.formatted(date: .abbreviated, time: .omitted)).font(.callout).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if release.prerelease { Text("Prerelease").foregroundStyle(.secondary) }
                            let on = app.copies.filter { $0.build?.id == file.id }.compactMap { library.device($0.device)?.name }
                            if !on.isEmpty { Text("On \(on.formatted(.list(type: .and)))").foregroundStyle(.secondary) }
                        }.padding(.vertical, 3)
                    }.clipShape(.rect(cornerRadius: 12))
                } else { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) }
            }.frame(height: 300)
            Text("An older version may not understand data that a newer one saved.").font(.callout).foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Install") {
                    let all = releases?.flatMap(\.files) ?? []
                    if let build = all.first(where: { $0.id == chosen }) { library.choose(build, for: app.id, passing: all.filter { $0.date > build.date }) }
                    dismiss()
                }.keyboardShortcut(.defaultAction).disabled(chosen == nil)
            }
        }
        .padding(22).frame(width: 480)
        .task { do { releases = try await library.releases(of: app) } catch { trouble = error as? Trouble ?? Trouble(.offline) } }
    }
}

/// When a release's files were renamed and it isn't clear which one is theirs.
struct FilePicker: View {
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    let app: ManagedApp
    @State private var chosen: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Which File Is \(app.name)?").font(.title2.bold())
            Text("Pick it once. DuoLoader remembers what you meant.").foregroundStyle(.secondary)
            List(app.choices, selection: $chosen) { Text($0.file).padding(.vertical, 4) }.frame(height: 160).clipShape(.rect(cornerRadius: 12))
            HStack {
                Button("None of These") { library.skip(app.id); dismiss() }
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Update") { if let build = app.choices.first(where: { $0.id == chosen }) { library.choose(build, for: app.id) }; dismiss() }.keyboardShortcut(.defaultAction).disabled(chosen == nil)
            }
        }.padding(22).frame(width: 420)
    }
}
