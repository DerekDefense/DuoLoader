import DuoSignCore
import SwiftUI

/// Another repository to sign for. A link is enough: DuoSign sees by itself what is there, and says what is missing.
struct AddProject: View {
    @Environment(Desk.self) private var desk
    @Environment(\.dismiss) private var dismiss
    @State private var link = ""
    @State private var found: Found?
    @State private var trouble: Trouble?
    @State private var isBusy = false
    @State private var isCopied = false
    @FocusState private var isTyping: Bool

    var body: some View {
        SheetFrame(title: found.map { $0.project.name } ?? "Add a Project", words: found.map { $0.project.repository } ?? "DuoSign shows its new releases too, and signs them with the same key.") {
            if let found {
                Card {
                    Line(isThere: true, title: "You can publish for it")
                    Line(isThere: found.provesFiles, title: found.provesFiles ? "GitHub proves where its files were built" : "GitHub doesn’t prove yet where its files were built")
                    Line(isThere: found.waitsAsDraft, title: found.waitsAsDraft ? "New releases wait for you as drafts" : "New releases don’t wait for you yet")
                }
                Text(words(found)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            } else {
                TextField("Link", text: $link, prompt: Text("Its link on GitHub")).textFieldStyle(.roundedBorder).controlSize(.large).focused($isTyping).onSubmit(look).disabled(isBusy)
            }
            if let trouble { TroubleWords(trouble: trouble) }
            HStack {
                if let found { Button(isCopied ? "Copied" : "Copy Instructions") { Clipboard.copy(found.instructions(publicHalf: desk.publicHalf ?? "")); isCopied = true }.sideButton() }
                Spacer()
                if isBusy { ProgressView().controlSize(.small) }
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                if found == nil { Button("Look", action: look).keyboardShortcut(.defaultAction).mainButton().disabled(link.isEmpty || isBusy) }
                else { Button("Add", action: add).keyboardShortcut(.defaultAction).mainButton().disabled(isBusy) }
            }.controlSize(.large)
        }
        .onAppear { isTyping = true }
    }
    private func words(_ found: Found) -> String {
        found.isReady ? "It can be signed. If \(found.project.name) updates itself, it also has to check your signature. The instructions say how."
            : "It can’t be signed until that is there. Send the instructions to whoever builds \(found.project.name)."
    }
    private func look() {
        guard !link.isEmpty, !isBusy else { return }
        isBusy = true; trouble = nil
        Task { do throws(Trouble) { found = try await desk.find(link) } catch { trouble = error }; isBusy = false }
    }
    private func add() {
        guard let found, !isBusy else { return }
        isBusy = true; trouble = nil
        Task { do throws(Trouble) { try await desk.add(found); dismiss() } catch { trouble = error }; isBusy = false }
    }
}

private struct Line: View {
    let isThere: Bool, title: String
    var body: some View {
        HStack(spacing: 12) {
            Group { if isThere { Image(systemName: "checkmark.circle.fill").foregroundStyle(.tint) } else { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange) } }.font(.title3).frame(width: 22)
            Text(title)
        }
    }
}
