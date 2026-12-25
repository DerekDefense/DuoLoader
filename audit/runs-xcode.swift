// An app that does nothing but run Apple's xcodebuild once, as DuoLoader does. What macOS notes about this one comes from xcodebuild.
import SwiftUI
@main struct RunsXcode: App {
    init() {
        let words = ProcessInfo.processInfo.environment["WORDS"]!.split(separator: "|").map(String.init)
        DispatchQueue.global().async { let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/env"); p.arguments = words; p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice; try? p.run(); p.waitUntilExit() }
    }
    var body: some Scene { WindowGroup { Text("Running xcodebuild").padding(100) } }
}
