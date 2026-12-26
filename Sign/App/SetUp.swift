import DuoSignCore
import SwiftUI

/// Four steps, once: a key, a copy of it, its public half for the apps, and GitHub.
struct SetUp: View {
    let done: () -> Void
    @Environment(Desk.self) private var desk
    @AppStorage("hasCopy") private var hasCopy = false
    @AppStorage("hasGivenHalf") private var hasGivenHalf = false
    @State private var sheet: KeySheet?

    private var next: Int { desk.publicHalf == nil ? 1 : !hasCopy ? 2 : !hasGivenHalf ? 3 : isSignedIn ? 5 : 4 }
    private var isSignedIn: Bool { if case .ready = desk.github { true } else { false } }

    var body: some View {
        VStack(spacing: 24) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 112, height: 112).accessibilityHidden(true)
            VStack(spacing: 6) {
                Text("Your releases, signed by you").font(.largeTitle.bold()).multilineTextAlignment(.center)
                Text("DuoLoader, DuoShine and DuoLight install only versions that were signed with your key.").font(.title3).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            .fixedSize(horizontal: false, vertical: true)
            Card {
                StepRow(number: 1, next: next, title: desk.publicHalf == nil ? "Make your key" : "Your key is on this Mac", detail: "It stays on this Mac, locked with a password that you choose.") {
                    if desk.publicHalf == nil {
                        Button("Make Key…") { sheet = .make }.mainButton()
                        Menu("More", systemImage: "ellipsis") { Button("Put Back a Saved Key…") { sheet = .restore } }.menuIndicator(.hidden).labelStyle(.iconOnly).sideButton().fixedSize()
                    }
                }
                StepRow(number: 2, next: next, title: hasCopy ? "A copy is saved" : "Save a copy of the key", detail: "The key itself, not only its password. Without a copy, a lost Mac means a lost key, and everyone has to install the apps by hand again.") {
                    if next == 2 { Button("Save a Copy…") { sheet = .copy }.mainButton() } else if next > 2 { Button("Save Again…") { sheet = .copy }.sideButton() }
                }
                StepRow(number: 3, next: next, title: "Give the apps the public half", detail: "Send this line to whoever builds them. It isn’t secret.") {
                    if next >= 3 { CopyHalf(isMain: next == 3) { hasGivenHalf = true } }
                }
                StepRow(number: 4, next: next, title: isSignedIn ? "GitHub is connected" : "Connect to GitHub", detail: "To see your new releases before anyone else does, and to publish them.") {
                    if next >= 4 { GitHubButton(isMain: true) }
                }
            }
            GitHubCode()
            if let trouble = desk.trouble { TroubleWords(trouble: trouble).frame(maxWidth: .infinity, alignment: .leading) }
            if next == 5 { Button("Continue", action: done).keyboardShortcut(.defaultAction).mainButton().controlSize(.extraLarge) }
        }
        .sheet(item: $sheet) { sheet in Shaded { sheet.view } }
    }
}

private struct StepRow<Buttons: View>: View {
    let number: Int, next: Int, title: String, detail: String
    @ViewBuilder let buttons: Buttons
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: number < next ? "checkmark.circle.fill" : "\(number).circle").font(.title2).foregroundStyle(number > next ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.tint))
                .accessibilityLabel(number < next ? "Done" : "Step \(number)")
            VStack(alignment: .leading, spacing: 2) {
                Text(title).fontWeight(.medium).foregroundStyle(number > next ? .secondary : .primary)
                if number >= next { Text(detail).font(.callout).foregroundStyle(.secondary) }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            HStack { buttons }
        }
    }
}

struct CopyHalf: View {
    var isMain = false
    var done: () -> Void = {}
    @Environment(Desk.self) private var desk
    @State private var isCopied = false
    var body: some View {
        let button = Button(isCopied ? "Copied" : "Copy Public Half") {
            Clipboard.copy(desk.publicHalf ?? ""); isCopied = true
            Task { try? await Task.sleep(for: .seconds(2)); isCopied = false; done() }
        }
        if isMain { button.mainButton() } else { button.sideButton() }
    }
}

struct GitHubButton: View {
    var isMain = false
    @Environment(Desk.self) private var desk
    @State private var work: Task<Void, Never>?
    var body: some View {
        switch desk.github {
        case .unknown, .fetchingTool: ProgressView().controlSize(.small)
        case .waiting: Button("Cancel") { work?.cancel() }.sideButton()
        case .ready(let account): Text(account).foregroundStyle(.secondary)
        case .signedOut:
            let button = Button("Connect…") { work = Task { await desk.signIn() } }
            if isMain { button.mainButton() } else { button.sideButton() }
        }
    }
}

/// GitHub's page asks for this code, so that it knows which Mac is meant.
struct GitHubCode: View {
    @Environment(Desk.self) private var desk
    @Environment(\.openURL) private var openURL
    var body: some View {
        if desk.github == .fetchingTool { Text("Fetching GitHub’s own tool, about 15 MB…").font(.callout).foregroundStyle(.secondary) }
        if case .waiting(let code?) = desk.github {
            Card {
                VStack(spacing: 10) {
                    Text("Enter this code on GitHub’s page").fontWeight(.medium)
                    Text(code).font(.system(size: 34, weight: .semibold, design: .monospaced)).textSelection(.enabled)
                    Button("Copy Code and Open GitHub") { Clipboard.copy(code); openURL(URL(string: "https://github.com/login/device")!) }.mainButton().controlSize(.large)
                    Text("GitHub calls the app “GitHub CLI”. That is its own tool, which DuoSign uses.").font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity).padding(.vertical, 6)
            }
        }
    }
}

enum KeySheet: String, Identifiable {
    case make, restore, copy
    var id: Self { self }
    @ViewBuilder var view: some View { switch self { case .make: MakeKey(); case .restore: RestoreKey(); case .copy: SaveCopy() } }
}

struct SheetFrame<Content: View>: View {
    let title: String, words: String
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.title2.bold())
                Text(words).foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            content
        }
        .padding(24).frame(width: 440)
    }
}

private struct MakeKey: View {
    @Environment(Desk.self) private var desk
    @Environment(\.dismiss) private var dismiss
    @AppStorage("hasCopy") private var hasCopy = false
    @AppStorage("hasGivenHalf") private var hasGivenHalf = false
    @State private var password = ""
    @State private var again = ""
    @State private var trouble: Trouble?
    @State private var isBusy = false
    private var isLong: Bool { password.count >= SigningKey.shortest }
    var body: some View {
        SheetFrame(title: "Make Your Key", words: "Choose a password for it. Nobody can reset it, so save it in your password manager. With Touch ID, you need it only once more.") {
            VStack(alignment: .leading) {
                SecureField("Password", text: $password)
                SecureField("The same password again", text: $again).onSubmit(make)
                Text(!isLong ? "At least \(SigningKey.shortest) characters" : again.isEmpty ? "Now the same again" : again == password ? "Both are the same" : "They aren’t the same yet").font(.callout).foregroundStyle(.secondary)
            }
            .textFieldStyle(.roundedBorder).controlSize(.large)
            if let trouble { TroubleWords(trouble: trouble) }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Make Key", action: make).keyboardShortcut(.defaultAction).mainButton().disabled(!isLong || again != password || isBusy)
            }.controlSize(.large)
        }
    }
    private func make() {
        guard isLong, again == password, !isBusy else { return }
        isBusy = true
        Task { do throws(Trouble) { try await desk.makeKey(password: password); hasCopy = false; hasGivenHalf = false; dismiss() } catch { trouble = error }; isBusy = false }
    }
}

private struct RestoreKey: View {
    @Environment(Desk.self) private var desk
    @Environment(\.dismiss) private var dismiss
    @AppStorage("hasCopy") private var hasCopy = false
    @AppStorage("hasGivenHalf") private var hasGivenHalf = false
    @State private var password = ""
    @State private var trouble: Trouble?
    @State private var isBusy = false
    var body: some View {
        SheetFrame(title: "Put Back a Saved Key", words: "In your password manager, copy the secret half: everything from -----BEGIN to KEY-----. Then enter the key’s password here.") {
            SecureField("The key’s password", text: $password).textFieldStyle(.roundedBorder).controlSize(.large).onSubmit(restore)
            if let trouble { TroubleWords(trouble: trouble) }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Paste and Put Back", action: restore).keyboardShortcut(.defaultAction).mainButton().disabled(password.isEmpty || isBusy)
            }.controlSize(.large)
        }
    }
    private func restore() {
        guard !password.isEmpty, !isBusy else { return }
        isBusy = true
        let count = NSPasteboard.general.changeCount
        Task {
            do throws(Trouble) { try await desk.restoreKey(Clipboard.text, password: password); Clipboard.forget(count); hasCopy = true; hasGivenHalf = true; dismiss() } catch { trouble = error }
            isBusy = false
        }
    }
}

struct SaveCopy: View {
    @Environment(Desk.self) private var desk
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @AppStorage("hasCopy") private var hasCopy = false
    @State private var copied: Int?
    var body: some View {
        SheetFrame(title: "Save a Copy of Your Key", words: "The password opens the key, but it isn’t the key. You need both to sign on another Mac. Don’t send the key to anyone.") {
            Card {
                HStack { Text("1. Copy the key, a block of text"); Spacer(); let button = Button(copied == nil ? "Copy" : "Copied") { copied = Clipboard.copySecret(desk.secretHalf ?? "") }; if copied == nil { button.mainButton() } else { button.sideButton() } }
                HStack { Text("2. Paste it into Notes, beside its password"); Spacer(); Button("Open Passwords") { NSWorkspace.shared.open(URL(filePath: "/System/Applications/Passwords.app")) }.sideButton() }
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { if let copied { Clipboard.forget(copied) }; dismiss() }.keyboardShortcut(.cancelAction)
                let button = Button("It’s Saved") { if let copied { Clipboard.forget(copied) }; hasCopy = true; dismiss() }.disabled(copied == nil)
                if copied == nil { button.sideButton() } else { button.mainButton() }
            }.controlSize(.large)
            Text("This also clears the clipboard.").font(.callout).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .trailing)
        }
    }
}
