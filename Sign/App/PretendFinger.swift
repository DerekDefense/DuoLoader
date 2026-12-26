// Only for Sign/session.sh: GitHub's Macs have no fingerprint reader. A DuoSign that is given to anyone is built without this.
#if PRETEND_FINGER
import DuoSignCore
import Foundation

struct PretendFinger: Finger {
    let isThere = true
    func lock(_ password: String) throws -> Data { Data(password.utf8.reversed()) }
    func open(_ locked: Data, to reason: String) async -> Touch {
        let folder = URL.applicationSupportDirectory.appending(path: "DuoSign/pretend")
        try? Data(reason.utf8).write(to: folder.appending(path: "asked for a finger"))
        return switch try? String(contentsOf: folder.appending(path: "finger"), encoding: .utf8) {
        case "right": .password(String(decoding: locked.reversed(), as: UTF8.self))
        case "lost": .lost
        default: .cancelled
        }
    }
}
#endif
