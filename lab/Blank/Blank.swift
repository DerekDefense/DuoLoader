// An empty app that is never installed. Building it makes Xcode fetch a signing profile for whatever bundle ID it is given.
import SwiftUI
@main struct Blank: App { var body: some Scene { WindowGroup { Color.clear } } }
