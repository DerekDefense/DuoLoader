import DuoSignCore
import SwiftUI

/// The projects, and what waits to be signed.
struct Releases: View {
    @Environment(Desk.self) private var desk
    @State private var check: Check?
    @State private var isSavingCopy = false
    @State private var isAdding = false

    private var waiting: Int { desk.apps.map(\.waiting.count).reduce(0, +) }
    private var isConnected: Bool { if case .ready = desk.github { true } else { desk.github == .unknown } }

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack(spacing: 16) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 72, height: 72).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(!isConnected ? "GitHub isn’t connected" : waiting == 0 ? "Nothing to sign" : waiting == 1 ? "One release waits for you" : "\(waiting) releases wait for you").font(.title.bold())
                    Group {
                        if !isConnected { Text("Connect to it below, to see your releases.") } else if desk.isLooking { Text("Looking…") } else {
                            Text(waiting == 0 ? "A new one shows up here once GitHub has built it." : "Nobody else sees \(waiting == 1 ? "it until you publish it" : "them until you publish them").")
                        }
                    }.foregroundStyle(.secondary)
                }
                Spacer()
                Button("Look Again", systemImage: "arrow.clockwise") { Task { await desk.look() } }.labelStyle(.iconOnly).sideButton().controlSize(.large).disabled(desk.isLooking).help("Look for releases")
            }
            if let trouble = desk.trouble { TroubleWords(trouble: trouble) }
            Card(title: "Releases") {
                ForEach(desk.apps) { app in AppRow(app: app) { check = desk.check($0, of: app) } }
                HStack { Text("Another project of yours").foregroundStyle(.secondary); Spacer(); Button("Add Project…") { isAdding = true }.sideButton().disabled(!isConnected) }
            }
            Card(title: "Your Key") {
                HStack { Text("Public half, for the apps"); Spacer(); CopyHalf() }
                if desk.takesFinger { HStack { Text("Touch ID signs, instead of the password"); Spacer(); Button("Turn Off") { desk.forgetPassword() }.sideButton() } }
                HStack { Text("A copy, in case this Mac is lost"); Spacer(); Button("Save a Copy…") { isSavingCopy = true }.sideButton() }
                HStack {
                    Text("GitHub"); Spacer(); GitHubButton()
                    if case .ready = desk.github { Button("Sign Out") { Task { await desk.signOut() } }.sideButton() }
                }
            }
            GitHubCode()
        }
        .sheet(item: $check) { check in Shaded { SignSheet(check: check) } }
        .sheet(isPresented: $isSavingCopy) { Shaded { SaveCopy() } }
        .sheet(isPresented: $isAdding) { Shaded { AddProject() } }
        .task { while !Task.isCancelled { try? await Task.sleep(for: .seconds(300)); await desk.look() } }
    }
}

private struct AppRow: View {
    let app: Desk.App
    let open: (Draft) -> Void
    @Environment(Desk.self) private var desk
    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(app.name).fontWeight(.medium)
                if let published = app.published {
                    if published.signature == .other { Label("\(published.version) is published, but not the way you signed it", systemImage: "exclamationmark.triangle.fill").font(.callout).foregroundStyle(.orange) }
                    else { Text("\(published.version) is published\(published.signature == .mine ? ", signed by you" : "")").font(.callout).foregroundStyle(.secondary) }
                }
                else if desk.lastLook != nil, !app.isMissing, app.waiting.isEmpty { Text("Nothing is published yet").font(.callout).foregroundStyle(.secondary) }
                if app.isMissing { Label("GitHub doesn’t show it at the moment", systemImage: "exclamationmark.triangle.fill").font(.callout).foregroundStyle(.orange) }
                ForEach(app.waiting, id: \.self) { draft in Text("\(draft.version) waits for you\(draft.isPrerelease ? ", a prerelease" : "")").font(.callout).foregroundStyle(.tint) }
            }
            Spacer()
            ForEach(app.waiting, id: \.self) { draft in Button("Check \(draft.version)…") { open(draft) }.mainButton() }
            if app.isAdded { Button("Remove \(app.name)", systemImage: "minus.circle") { desk.remove(app) }.labelStyle(.iconOnly).buttonStyle(.borderless).help("Remove it from DuoSign. Nothing changes on GitHub.") }
        }
    }
}

/// One release: the code, the checks, the password or a finger.
private struct SignSheet: View {
    let check: Check
    @Environment(Desk.self) private var desk
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var code = ""
    @State private var password = ""
    @AppStorage("wantsTouchID") private var wantsTouchID = true
    @State private var work: Task<Void, Never>?
    @FocusState private var focus: Field?
    private enum Field { case code, password }

    private var isBusy: Bool { switch check.stage { case .checking, .signing: true; default: false } }
    private var source: String {
        switch check.stage {
        case .asking, .checking(.fetch), .checking(.list), .refused(.list): "The right source, and nothing changed since"
        default: "Built from source \(check.commit?.prefix(7) ?? ""), nothing changed since"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text(check.stage == .published ? "\(check.name) is published" : check.name).font(.title.bold())
                if check.stage == .published { Text("It’s signed by you. Everyone can get it from now on.").foregroundStyle(.secondary) }
                else if !check.draft.changes.isEmpty { ScrollView { Text(Notes.read(check.draft.changes)).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading) }.scrollBounceBehavior(.basedOnSize).frame(maxHeight: 120).fixedSize(horizontal: false, vertical: true) }
            }
            if check.stage == .asking {
                VStack(alignment: .leading, spacing: 6) {
                    TextField("Release code", text: $code, prompt: Text("Release code, such as 1a2b3c4")).textFieldStyle(.roundedBorder).font(.body.monospaced()).controlSize(.large).focused($focus, equals: .code).onSubmit(start)
                    Text("From the person who prepared this release, not from GitHub. It names the source code that was meant to be released.").font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Card {
                    StepLine(step: .fetch, check: check, title: "Fetched from GitHub")
                    StepLine(step: .list, check: check, title: source)
                    StepLine(step: .proof, check: check, title: check.proven.isEmpty ? "GitHub’s proof that it built them" : "GitHub’s proof for \(check.proven.count) \(check.proven.count == 1 ? "file" : "files")")
                }
            }
            if let trouble = check.trouble { TroubleWords(trouble: trouble) }
            if check.stage == .checked || check.stage == .signing {
                // With Touch ID, there is nothing to do here: Sign and Publish asks for the finger. The password comes only if that didn't work.
                if check.need == .password {
                    VStack(alignment: .leading, spacing: 8) {
                        SecureField("Your key’s password", text: $password).textFieldStyle(.roundedBorder).controlSize(.large).focused($focus, equals: .password).onSubmit(sign)
                        if check.canKeep { Toggle("Use Touch ID next time", isOn: $wantsTouchID) }
                        if check.canTouch { Button("Try Touch ID Again", systemImage: "touchid") { password = ""; Task { await check.signWithFinger() } }.sideButton() }
                    }.disabled(isBusy)
                }
            }
            HStack {
                if check.stage == .published { Button("Show on GitHub") { openURL(check.page) }.sideButton() }
                else if let source = check.source { Button("Show the Source") { openURL(source) }.sideButton() }
                Spacer()
                if check.stage == .signing { ProgressView().controlSize(.small) }
                switch check.stage {
                case .published: Button("Done") { dismiss() }.keyboardShortcut(.defaultAction).mainButton()
                case .refused: Button("Close") { dismiss() }.keyboardShortcut(.defaultAction).sideButton()
                default:
                    Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction).disabled(check.stage == .signing)
                    if check.stage == .asking { Button("Check", action: start).keyboardShortcut(.defaultAction).mainButton().disabled(Check.code(in: code) == nil) }
                    else { Button("Sign and Publish", action: sign).keyboardShortcut(.defaultAction).mainButton().disabled(check.stage != .checked || (check.need == .password && password.isEmpty)) }
                }
            }.controlSize(.large)
        }
        .padding(24).frame(width: 480)
        .interactiveDismissDisabled(isBusy)
        .onAppear { focus = .code }
        .onChange(of: check.stage) { if check.stage == .checked, check.need == .password { focus = .password } }
        .onChange(of: check.need) { if check.need == .password { focus = .password } }
        .onDisappear { work?.cancel(); check.close(); Task { await desk.look() } }
    }
    private func start() { work = Task { await check.start(code: code) } }
    private func sign() {
        guard check.need != .finger else { Task { await check.signWithFinger() }; return }
        guard check.need == .nothing || !password.isEmpty else { return }
        Task { await check.sign(password: password, keep: check.canKeep && wantsTouchID); password = "" }
    }
}

private struct StepLine: View {
    let step: Check.Step, check: Check, title: String
    var body: some View {
        HStack(spacing: 12) {
            Group {
                switch check.stage {
                case .checking(let now) where now == step: ProgressView().controlSize(.small)
                case .checking(let now) where now.rawValue < step.rawValue: Image(systemName: "circle.dotted").foregroundStyle(.tertiary)
                case .refused(let at) where at == step: Image(systemName: "xmark.octagon.fill").foregroundStyle(.red)
                case .refused(let at) where at.rawValue < step.rawValue: Image(systemName: "circle.dotted").foregroundStyle(.tertiary)
                default: Image(systemName: "checkmark.circle.fill").foregroundStyle(.tint)
                }
            }
            .font(.title3).frame(width: 22)
            Text(title)
        }
    }
}
