// An app that does nothing: a window with a text field, and a menu bar item, like DuoLoader's. What macOS notes about this one, it notes about any app.
import SwiftUI
@main struct Empty: App {
    @State private var text = ""
    var body: some Scene {
        WindowGroup { TextField("Text", text: $text).padding(100) }
        MenuBarExtra("Empty", systemImage: "circle") { Button("Quit") { NSApp.terminate(nil) } }
    }
}
