import AppKit
import DuoLoaderCore
import SwiftUI

/// DuoLoader's own update as a small notice: at the foot of the window and at the top of the menu bar's window.
struct UpdateNotice: View {
    @Environment(Updater.self) private var updater
    var body: some View {
        let words = updater.words
        HStack(alignment: .top, spacing: 10) {
            Image(nsImage: Shade.chosen.picture ?? NSApp.applicationIconImage).resizable().frame(width: 38, height: 38).padding(-3).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(words.title).fontWeight(.medium).fixedSize(horizontal: false, vertical: true)
                if let detail = words.detail { Text(detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
                UpdateButtons().padding(.top, 6)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .contain)
    }
}

/// The notice under the first page, as floating glass.
struct FirstNotice: View {
    @Environment(Updater.self) private var updater
    var body: some View {
        if updater.isWorthShowing { UpdateNotice().padding(14).frame(width: 340).glassEffect(.regular, in: .rect(cornerRadius: 20)).padding(.bottom, 20) }
    }
}

/// The notice at the foot of the sidebar, which is glass already, so this is a quiet card. It lies over the list, which can be scrolled
/// clear of it: a safeAreaInset that turns up later pushes the contents out of the window.
struct SidebarNotice: ViewModifier {
    @Environment(Updater.self) private var updater
    func body(content: Content) -> some View {
        content
            .contentMargins(.bottom, updater.isWorthShowing ? 130 : 0, for: .scrollContent)
            .overlay(alignment: .bottom) {
                if updater.isWorthShowing { UpdateNotice().padding(12).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous)).padding(10) }
            }
    }
}

/// What can be done about it at the moment.
struct UpdateButtons: View {
    @Environment(Keeper.self) private var keeper
    @Environment(Updater.self) private var updater
    @Environment(\.openURL) private var openURL
    var body: some View {
        switch updater.stage {
        case .downloading(let part) where part > 0: ProgressView(value: part).frame(maxWidth: 220)
        case .downloading, .checking, .waiting, .opening: ProgressView().controlSize(.small)
        case .resting:
            if let problem = updater.problem { afterwards(problem) }
            else if let offer = updater.offer {
                HStack {
                    Button("Update") { updater.update() }.mainButton().help("Downloads DuoLoader \(offer.number), puts it in the place of this one, and opens it")
                    Menu("More about \(offer.number)", systemImage: "ellipsis") {
                        Button("What’s New") { openURL(offer.page) }
                        Button("Skip This Version") { updater.skip() }
                    }.menuIndicator(.hidden).labelStyle(.iconOnly).sideButton().fixedSize()
                }
            } else if updater.cameFrom != nil {
                HStack {
                    Button("What’s New") { openURL(URL(string: "https://github.com/DerekDefense/DuoLoader/releases/tag/v\(updater.myself.number)")!) }.sideButton()
                    Button("Done") { updater.seenWhatIsNew() }.sideButton()
                }
            }
        }
    }

    @ViewBuilder private func afterwards(_ problem: Updater.Problem) -> some View {
        HStack {
            switch problem {
            case .notAllowed(let new):
                Button("Open System Settings") { openURL(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AppBundles")!) }.sideButton()
                Menu("More", systemImage: "ellipsis") {
                    Button("Try Again") { updater.update() }
                    Button("Show the New DuoLoader in Finder") { NSWorkspace.shared.activateFileViewerSelecting([new]) }
                }.menuIndicator(.hidden).labelStyle(.iconOnly).sideButton().fixedSize()
            case .notMovedYet: Button("Show in Finder") { NSWorkspace.shared.open(URL(fileURLWithPath: "/Applications")) }.sideButton()
            case .needsNewerSystem: Button("Skip This Version") { updater.skip() }.sideButton()
            case .github, .damaged: Button("Try Again") { updater.update() }.sideButton()
            }
        }
    }
}

/// The part of Settings about DuoLoader itself.
struct UpdateSettings: View {
    @Environment(Updater.self) private var updater
    var body: some View {
        @Bindable var updater = updater
        let words = updater.words, isQuiet = updater.stage == .resting && updater.problem == nil && updater.offer == nil
        Section {
            LabeledContent {
                if isQuiet { Button("Check for Updates") { Task { await updater.look() } }.disabled(updater.looking) } else { UpdateButtons() }
            } label: {
                Text(words.title)
                if let detail = words.detail { Text(detail) }
                else if isQuiet, !updater.looking, let last = updater.lastLook { Text("Checked \(last.formatted(.relative(presentation: .named)))") }
            }
            Toggle("Look for a new DuoLoader once a day", isOn: $updater.looksByItself)
            Toggle("Include prereleases of DuoLoader", isOn: $updater.prereleases)
        } footer: { Text("DuoLoader tells you about a new version, and updates itself only when you click Update.").foregroundStyle(.secondary) }
    }
}

extension Updater {
    /// Quits DuoLoader and opens the app at this place once it's gone.
    static func openAgain(_ app: URL) {
        let again = Process()
        again.executableURL = URL(fileURLWithPath: "/bin/sh")
        again.arguments = ["-c", #"while /bin/kill -0 "$1" 2>/dev/null; do /bin/sleep 0.2; done; /usr/bin/open "$2""#, "sh", String(getpid()), app.path]
        try? again.run()
        NSApp.terminate(nil)
    }

    static var forThisApp: Updater {
        let info = Bundle.main.infoDictionary ?? [:], system = ProcessInfo.processInfo.operatingSystemVersion
        return Updater(myself: Myself(app: Bundle.main.bundleURL, identifier: Bundle.main.bundleIdentifier ?? "", number: info["CFBundleShortVersionString"] as? String ?? "0",
                                      system: "\(system.majorVersion).\(system.minorVersion).\(system.patchVersion)", key: releaseKey))
    }
    static var releaseKey: String { Bundle.main.infoDictionary?["DuoReleaseKey"] as? String ?? "" }
}
