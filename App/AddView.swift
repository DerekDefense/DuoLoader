import DuoLoaderCore
import SwiftUI
import UniformTypeIdentifiers

/// Adding an app. The first time it fills the window; after that it's a sheet.
struct AddView: View {
    let isFirst: Bool
    @Environment(Library.self) private var library
    @State private var draft: Draft?
    var body: some View {
        Group { if let draft { AddSteps(draft: draft, isFirst: isFirst) } else { Color.clear } }
            .onAppear { if draft == nil { draft = Draft(library: library) } }
            .onDisappear { draft?.close(); draft = nil }
    }
}

private struct AddSteps: View {
    @Bindable var draft: Draft
    let isFirst: Bool
    @Environment(Keeper.self) private var keeper
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var isChoosing = false
    @State private var isOver = false
    @State private var staysOpen = true
    @State private var ticked = false
    @FocusState private var fieldIsFocused: Bool

    var body: some View {
        Group { if draft.source == nil { start } else { details } }
            .padding(28)
            .frame(maxWidth: 520).frame(maxWidth: .infinity, maxHeight: isFirst ? .infinity : nil)
            .overlay { if isOver { RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(.tint, lineWidth: 3).padding(8) } }
            .dropDestination(for: URL.self) { urls, _ in
                guard let url = urls.first else { return false }
                if url.isFileURL { open(url) } else { text = url.absoluteString; look() }
                return true
            } isTargeted: { isOver = $0 }
            .fileImporter(isPresented: $isChoosing, allowedContentTypes: [UTType(filenameExtension: "ipa") ?? .item, .folder]) { if let url = try? $0.get() { open(url) } }
            .onChange(of: keeper.toAdd, initial: true) { if let url = keeper.toAdd { keeper.toAdd = nil; open(url) } }
            .onChange(of: library.reachable, initial: true) {
                // Devices can turn up after the window did. Once they've been ticked, the ticks are theirs.
                if isFirst, !ticked, !library.reachable.isEmpty { ticked = true; draft.chosen = library.reachable }
            }
            .animation(.default, value: draft.source)
    }

    private func look() { Task { await draft.look(at: text) } }
    private func open(_ url: URL) { Task { await draft.open(url) } }

    // MARK: Where it comes from

    private var start: some View {
        VStack(spacing: 20) {
            if isFirst {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 112, height: 112).accessibilityHidden(true)
                VStack(spacing: 6) {
                    Text("Your apps, on your iPhone and iPad").font(.largeTitle.bold()).multilineTextAlignment(.center)
                    Text("Set an app up once. DuoLoader keeps it up to date and opening.").font(.title3).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
            } else { Text("Add an App").font(.title2.bold()) }
            HStack {
                TextField("GitHub link", text: $text, prompt: Text("Paste a GitHub link")).textFieldStyle(.roundedBorder).focused($fieldIsFocused).onSubmit(look)
                if draft.looking { ProgressView().controlSize(.small).frame(width: 60) } else {
                    Button("Continue", action: look).buttonStyle(.glassProminent).disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }.controlSize(.extraLarge).frame(maxWidth: 420)
            if let trouble = draft.trouble { explain(trouble) }
            VStack(spacing: 8) {
                Button("Choose File or Folder…") { isChoosing = true }.buttonStyle(.glass).controlSize(.large)
                Text("or drop an IPA here").font(.callout).foregroundStyle(.secondary)
            }
            if !isFirst { HStack { Spacer(); Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction) } }
        }
        .onAppear { fieldIsFocused = true }
    }

    private func explain(_ trouble: Trouble) -> some View {
        let words = trouble.words(device: "the device", kind: "iPhone", app: "this app")
        return VStack(spacing: 2) { Text(words.title).fontWeight(.medium).foregroundStyle(.orange); Text(words.detail).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center) }
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: What goes where

    private var details: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 16) {
                if let facts = draft.build?.facts { IconPicture(image: draft.icon.flatMap(NSImage.init(data:)), name: facts.name, size: 72) }
                else { Image(systemName: "app.dashed").font(.system(size: 60, weight: .ultraLight)).foregroundStyle(.tertiary).frame(width: 72, height: 72).accessibilityHidden(true) }
                VStack(alignment: .leading, spacing: 3) {
                    Text(draft.build?.facts?.name ?? draft.source?.title ?? "").font(.title.bold()).lineLimit(1)
                    if let part = draft.progress { ProgressView(value: part).frame(maxWidth: 220) }
                    else if draft.looking { Text("Reading the file…").foregroundStyle(.secondary) }
                    else if let facts = draft.build?.facts { Text("Version \(facts.version)").foregroundStyle(.secondary) }
                    else if draft.files.count > 1 { Text("Which file is your app?").foregroundStyle(.secondary) }
                }
            }
            if let trouble = draft.trouble { explain(trouble).frame(maxWidth: .infinity) }
            // Long lists scroll, so that the button to go on is always there.
            ViewThatFits(in: .vertical) { choices; ScrollView { choices }.frame(minHeight: 260) }
            if let app = draft.existing { Label("\(app.name) is already in DuoLoader. From now on it’s updated from here.", systemImage: "info.circle").foregroundStyle(.secondary) }
            if isFirst, draft.build != nil {
                VStack(alignment: .leading, spacing: 8) {
                    Toggle("Open DuoLoader at login, so apps stay up to date and keep opening", isOn: $staysOpen)
                    if !library.settings.ownAppsNoticeSeen { Text("DuoLoader is for apps you make, or have permission to sign. They’re signed with your Apple account, by Xcode.").font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
                }
            }
            HStack {
                Button("Back") { draft.startAgain() }
                Spacer()
                if !isFirst { Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction) }
                Button(installTitle) { finish() }.keyboardShortcut(.defaultAction).buttonStyle(.glassProminent).disabled(!draft.isReady || targets.isEmpty)
            }.controlSize(.large)
        }
    }

    private var choices: some View {
        VStack(alignment: .leading, spacing: 20) {
            if draft.releases.count > 1 || draft.files.count > 1 || draft.isLocal { build }
            // Which file comes first. Where it goes only matters after that.
            if draft.build != nil || draft.files.count == 1 {
                devices
                if library.teams.count > 1 { team }
            }
        }
    }

    private var targets: [Device] { library.devices.filter { draft.chosen.contains($0.id) && draft.obstacle(on: $0) == nil } }
    private func hasIt(_ device: Device) -> Bool { draft.existing?.copies.first { $0.device == device.id }?.build?.id == draft.build?.id && draft.build != nil && draft.existing != nil }
    private var installTitle: String {
        // Everything chosen has this build already. Then this only changes where it's updated from.
        if targets.allSatisfy(hasIt), !targets.isEmpty { return "Save" }
        let names = targets.filter { !hasIt($0) }.map { $0.isPad ? "iPad" : "iPhone" }
        return switch names.count { case 0: "Install"; case 1: "Install on \(names[0])"; case 2 where Set(names).count == 2: "Install on iPhone and iPad"; default: "Install on \(names.count) Devices" }
    }

    @ViewBuilder private var build: some View {
        Card {
            if let release = draft.release, draft.releases.count > 1 {
                Row("Version") { Picker("Version", selection: Binding { release } set: { new in Task { await draft.pick(new) } }) {
                    ForEach(draft.releases) { Text($0.prerelease ? "\($0.title) (prerelease)" : $0.title).tag($0) }
                }.labelsHidden().fixedSize() }
            }
            if draft.files.count > 1 {
                ForEach(draft.files) { file in
                    Button { Task { if draft.isLocal { await draft.open(local: file) } else { await draft.pick(file) } } } label: {
                        HStack { Text(file.file); Spacer(); if draft.build?.file == file.file { Image(systemName: "checkmark").foregroundStyle(.tint) } }.contentShape(.rect)
                    }.buttonStyle(.plain).accessibilityAddTraits(draft.build?.file == file.file ? .isSelected : [])
                }
            }
            if draft.isLocal { Toggle("Look for newer builds in “\(draft.source?.title ?? "")”", isOn: $draft.watches).toggleStyle(TrailingSwitch()) }
        }
    }

    private var devices: some View {
        Card(title: "Install On") {
            if library.devices.isEmpty {
                if let trouble = library.macTrouble {
                    let words = trouble.words(device: "", kind: "iPhone", app: "")
                    VStack(alignment: .leading, spacing: 8) {
                        Text(words.title).fontWeight(.medium); Text(words.detail).foregroundStyle(.secondary)
                        HStack { ForEach(words.actions.filter { $0 != .tryAgain }, id: \.self) { act in Button(act.title) { keeper.act(act, UUID(), nil) } } }
                    }
                } else {
                    HStack(spacing: 12) {
                        ProgressView().controlSize(.small)
                        Text("Connect your iPhone or iPad with a cable, unlock it, and tap Trust. After that, Wi-Fi is enough.").foregroundStyle(.secondary)
                    }
                }
            }
            ForEach(library.devices) { device in
                let obstacle = draft.obstacle(on: device)
                HStack(spacing: 10) {
                    DeviceSymbol(device: device)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(device.name)
                        if let obstacle { Text(obstacle.words(device: device.name, kind: device.isPad ? "iPad" : "iPhone", app: "This app").title).font(.callout).foregroundStyle(.orange) }
                        else { Text(hasIt(device) ? "Has \(draft.build?.title ?? "it")" : library.reachable.contains(device.id) ? device.model : "Gets it when it’s back").font(.callout).foregroundStyle(.secondary) }
                    }
                    Spacer()
                    Toggle(device.name, isOn: Binding { draft.chosen.contains(device.id) && obstacle == nil } set: { if $0 { draft.chosen.insert(device.id) } else { draft.chosen.remove(device.id) } })
                        .toggleStyle(.checkbox).labelsHidden().disabled(obstacle != nil)
                }
            }
        }
    }

    private var team: some View {
        Picker("Signed by", selection: Binding { library.team?.id ?? "" } set: { new in library.change { $0.team = new } }) {
            ForEach(library.teams) { Text($0.free == true ? "\($0.name), free" : $0.name).tag($0.id) }
        }
    }

    private func finish() {
        if isFirst, staysOpen { keeper.opensAtLogin = true }
        Task {
            if let id = await draft.finish() { keeper.selection = id; keeper.askToNotify() }
            keeper.isAdding = false
        }
    }
}
