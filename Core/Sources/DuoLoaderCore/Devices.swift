import Foundation

/// An app as a device describes it.
public struct Seen: Hashable, Sendable {
    public var bundleID: String
    public var name: String
    public var version: String
    public var number: String
    /// Whether this can be another build than the one with these facts. If the device didn't say, it can't be told.
    func differs(from facts: IPAFacts) -> Bool { version != "?" && version != facts.version || number != "?" && number != facts.number }
    /// Where iOS keeps it. iOS makes a new place for every install, so a new place means that an install went through.
    public var place: String?
}

/// Talks to the iPhone and iPad through Apple's `devicectl`.
struct Devices: Sendable {
    let tools: Toolbox

    struct Found: Sendable { var device: Device; var reachable: Bool }

    private func devicectl(_ words: [String], limit: Double) async -> (result: ToolResult, json: [String: Any]?) {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("duoloader-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: file) }
        let result = await tools.run(["xcrun", "devicectl"] + words + ["--json-output", file.path], limit: limit)
        let json = (try? Data(contentsOf: file)).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        return (result, json)
    }

    /// nil when that took longer than `limit`, which says nothing about the devices.
    func list(limit: Double) async throws -> [Found]? {
        let (result, json) = await devicectl(["list", "devices"], limit: limit)
        if result.gaveUp { return nil }
        guard let devices = (json?["result"] as? [String: Any])?["devices"] as? [[String: Any]] else {
            throw Trouble.fromXcode(result.everything, macLocked: false)
        }
        return devices.compactMap { one in
            let hardware = one["hardwareProperties"] as? [String: Any] ?? [:], about = one["deviceProperties"] as? [String: Any] ?? [:]
            let link = one["connectionProperties"] as? [String: Any] ?? [:]
            guard let id = one["identifier"] as? String, let platform = hardware["platform"] as? String, ["iOS", "iPadOS"].contains(platform),
                  (hardware["reality"] as? String ?? "physical") == "physical" else { return nil }
            let kind = hardware["deviceType"] as? String ?? "", model = hardware["marketingName"] as? String ?? (kind.isEmpty ? "Device" : kind)
            let isPad = kind == "iPad" || platform == "iPadOS" || model.hasPrefix("iPad")
            let device = Device(id: id, udid: hardware["udid"] as? String ?? "", name: about["name"] as? String ?? model, model: model, isPad: isPad,
                                system: about["osVersionNumber"] as? String ?? "", developerMode: (about["developerModeStatus"] as? String ?? "enabled") != "disabled",
                                paired: (link["pairingState"] as? String ?? "paired") == "paired")
            // "disconnected" only means that nothing is using it now. "unavailable" means that it can't be reached.
            return Found(device: device, reachable: (link["tunnelState"] as? String ?? "unavailable") != "unavailable")
        }
    }

    /// The apps from developers on a device, or just one of them. Throws when the device couldn't be asked, which isn't the same as "it isn't there".
    /// A question that began while a device slept can stay stuck after it woke, for as long as Apple's tool waits. `limit` ends it sooner, so that it can be asked anew.
    func apps(on device: Device, bundleID: String? = nil, limit: Double = 60) async throws -> [Seen] {
        let (result, json) = await devicectl(["device", "info", "apps", "--device", device.id] + (bundleID.map { ["--bundle-id", $0] } ?? []), limit: limit)
        guard result.ok, let apps = (json?["result"] as? [String: Any])?["apps"] as? [[String: Any]] else { throw Trouble.fromDevice(told(result, json)) }
        return apps.compactMap { one in
            guard let id = one["bundleIdentifier"] as? String, bundleID == nil || id == bundleID else { return nil }
            return Seen(bundleID: id, name: one["name"] as? String ?? id, version: one["version"] as? String ?? "?", number: one["bundleVersion"] as? String ?? "?", place: one["url"] as? String)
        }
    }

    func isLocked(_ device: Device) async -> Bool {
        let (_, json) = await devicectl(["device", "info", "lockState", "--device", device.id], limit: 30)
        return (json?["result"] as? [String: Any])?["passcodeRequired"] as? Bool ?? false
    }

    func install(_ app: URL, on device: Device) async -> Trouble? {
        let (result, json) = await devicectl(["device", "install", "app", "--device", device.id, app.path], limit: 900)
        return result.ok ? nil : Trouble.fromDevice(told(result, json))
    }

    /// Erases the app and its data. Only ever called after the person agreed, for this app on this device.
    func uninstall(_ bundleID: String, from device: Device) async -> Trouble? {
        let (result, json) = await devicectl(["device", "uninstall", "app", "--device", device.id, bundleID], limit: 120)
        return result.ok ? nil : Trouble.fromDevice(told(result, json))
    }

    /// devicectl prints a short message and puts the real reason deeper in its JSON.
    private func told(_ result: ToolResult, _ json: [String: Any]?) -> String {
        var found: [String] = []
        func dig(_ value: Any) {
            switch value {
            case let text as String: found.append(text)
            case let list as [Any]: list.forEach(dig)
            case let some as [String: Any]: some.sorted { $0.key < $1.key }.forEach { dig($0.value) }
            default: break
            }
        }
        if let error = json?["error"] { dig(error) }
        return result.everything + "\n" + found.joined(separator: "\n")
    }
}
