// A throwaway. It exists to find out what can be built, clicked and photographed on a GitHub Mac.
import SwiftUI
import UniformTypeIdentifiers

@Observable final class Model {
    var selected: String? = "Sample One"
    var updates = 0
    var file = "No file yet"
    var word = ""
}

@main struct TrialApp: App {
    @State private var model = Model()
    var body: some Scene {
        Window("Trial", id: "main") { MainView().environment(model) }
            .defaultSize(width: 880, height: 560)
        MenuBarExtra("Trial", systemImage: "arrow.down.app") { PanelView().environment(model) }
            .menuBarExtraStyle(.window)
    }
}

struct MainView: View {
    @Environment(Model.self) private var model
    @State private var choosing = false
    @State private var over = false
    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            List(["Sample One", "Sample Two"], id: \.self, selection: $model.selected) { name in
                Label(name, systemImage: "app.fill")
            }
        } detail: {
            VStack(spacing: 18) {
                Image(systemName: "app.gift.fill").font(.system(size: 72)).foregroundStyle(.tint)
                Text(model.selected ?? "Nothing chosen").font(.largeTitle.bold())
                Text("Updated \(model.updates) times")
                Text(model.file).foregroundStyle(.secondary)
                TextField("A word", text: $model.word).frame(width: 220)
                HStack {
                    Button("Choose File") { choosing = true }.buttonStyle(.glass)
                    Button("Update") { model.updates += 1 }.buttonStyle(.glassProminent)
                }.controlSize(.large)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(over ? AnyShapeStyle(.tint.opacity(0.2)) : AnyShapeStyle(.clear))
            .dropDestination(for: URL.self) { urls, _ in model.file = "Dropped \(urls.first?.lastPathComponent ?? "nothing")"; return true } isTargeted: { over = $0 }
            .toolbar { Button("Add", systemImage: "plus") { choosing = true } }
        }
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.item]) { result in
            model.file = "Chose \((try? result.get().lastPathComponent) ?? "nothing")"
        }
    }
}

struct PanelView: View {
    @Environment(Model.self) private var model
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Sample One").font(.headline)
            Text("Updated \(model.updates) times")
            Button("Update from Menu") { model.updates += 1 }.buttonStyle(.glassProminent)
        }.padding().frame(width: 260, alignment: .leading)
    }
}
