// Stands in for "an app you are developing". It shows whether an update kept its data, and how long it is signed for.
import SwiftUI

@main struct TestApp: App {
    init() {
        let store = UserDefaults.standard
        if store.object(forKey: "first") == nil { store.set(Date.now, forKey: "first") }
        store.set(store.integer(forKey: "opened") + 1, forKey: "opened")
    }
    var body: some Scene { WindowGroup { Facts() } }
}

struct Facts: View {
    private let info = Bundle.main.infoDictionary ?? [:]
    private var signedUntil: Date? {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"), let data = try? Data(contentsOf: url),
              let start = data.range(of: Data("<?xml".utf8)), let end = data.range(of: Data("</plist>".utf8)) else { return nil }
        let list = try? PropertyListSerialization.propertyList(from: data[start.lowerBound..<end.upperBound], format: nil) as? [String: Any]
        return list?["ExpirationDate"] as? Date
    }
    var body: some View {
        let store = UserDefaults.standard
        List {
            Section { Text("Version \(info["CFBundleShortVersionString"] as? String ?? "?")").font(.largeTitle.bold()) }
            LabeledContent("Name", value: info["CFBundleDisplayName"] as? String ?? "?")
            LabeledContent("First opened") { Text(store.object(forKey: "first") as? Date ?? .now, format: .dateTime.day().month().hour().minute().second()) }
            LabeledContent("Times opened", value: "\(store.integer(forKey: "opened"))")
            LabeledContent("Signed until") { if let signedUntil { Text(signedUntil, format: .dateTime.day().month().year().hour().minute()) } else { Text("not signed for a device") } }
        }
    }
}
