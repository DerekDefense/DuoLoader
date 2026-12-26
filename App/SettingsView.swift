import DuoLoaderCore
import SwiftUI

struct SettingsView: View {
    @Environment(Keeper.self) private var keeper
    @Environment(Library.self) private var library
    var body: some View {
        @Bindable var keeper = keeper
        Form {
            Section { LabeledContent("Colour") { ShadePicker() } }
            Section {
                Picker("Check GitHub for new builds", selection: Binding { library.settings.every } set: { new in library.change { $0.every = new } }) {
                    Text("Every 15 minutes").tag(15); Text("Every hour").tag(60); Text("Every 6 hours").tag(360); Text("Once a day").tag(1440)
                }
                Toggle("Open at login", isOn: $keeper.opensAtLogin)
                LabeledContent("Notifications") {
                    switch keeper.mayNotify {
                    case true?: Text("On")
                    case false?: Button("Turn On in System Settings…") { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension")!) }
                    case nil: Button("Allow…") { keeper.askToNotify() }
                    }
                }
            } footer: { Text("DuoLoader has to be open to update and renew apps. Its window can stay closed.").foregroundStyle(.secondary) }
            Section {
                Picker("Before signing runs out", selection: Binding { library.settings.renewal } set: { new in library.change { $0.renewal = new } }) {
                    Text("Renew it by itself").tag(DuoLoaderCore.Settings.Renewal.automatic)
                    Text("Remind me").tag(DuoLoaderCore.Settings.Renewal.remind)
                }
                if library.teams.count > 1 {
                    Picker("Sign with", selection: Binding { library.team?.id ?? "" } set: { new in library.change { $0.team = new } }) { ForEach(library.teams) { Text($0.name).tag($0.id) } }
                } else { LabeledContent("Sign with", value: library.team?.name ?? "No account in Xcode") }
            } footer: { Text(library.team?.free == false ? "Apps signed with your account open for up to a year." : "Apps signed with a free Apple account open for seven days. Renewing keeps their data and version.").foregroundStyle(.secondary) }
            UpdateSettings()
        }
        .task { await keeper.lookIfItMayNotify() }
        .formStyle(.grouped).frame(width: 480).fixedSize(horizontal: false, vertical: true)
    }
}
