import Foundation

/// Something that stopped, and what can be done about it. The words are in Story.swift.
public struct Trouble: Codable, Hashable, Sendable, Error {
    public enum Kind: String, Codable, Sendable, CaseIterable {
        // These pass by themselves, so DuoLoader keeps trying.
        case away, preparing, locked, offline, githubBusy, macLocked
        // These need a person.
        case notPaired, developerModeOff, deviceFull, tooManyApps, needsNewerSystem, wrongDevice
        case signedOut, noTeam, agreement, keychain, noPrivateKey, tooManyAppIDs, tooManyDevices, bundleIDTaken, capability
        case noXcode, xcodeSetup, xcodeLicence, noPlatform
        case wouldErase, mightLose, declinedErase, removed, changedElsewhere
        case differentProduct, whichFile, noFile, repositoryGone, folderGone, damaged, unsigned, notForDevices, fromAppStore
        case renewalStuck, unknown
    }
    public var kind: Kind
    /// A name, a version or a list that belongs in the sentence.
    public var about: String?
    /// What the tool said, without anything private.
    public var technical: String?
    public init(_ kind: Kind, about: String? = nil, technical: String? = nil) {
        self.kind = kind; self.about = about; self.technical = technical.map(Trouble.withoutPrivateDetails)
    }

    public var passes: Bool { [.away, .preparing, .locked, .offline, .githubBusy, .macLocked].contains(kind) }
    /// Caused by the account or by Xcode, so it stops every app at once, and fixing it lets them all go on.
    public var isAboutMac: Bool {
        [.signedOut, .noTeam, .agreement, .keychain, .noPrivateKey, .noXcode, .xcodeSetup, .xcodeLicence, .noPlatform].contains(kind)
    }

    /// Going on without them could cost data, or go against what they decided. Only a click changes these.
    var isTheirDecision: Bool { [.wouldErase, .mightLose, .declinedErase, .removed, .changedElsewhere].contains(kind) }
    /// Something about the newer build or its file. The build that is on the device can still be renewed.
    var sparesRenewal: Bool { !isTheirDecision && !isAboutMac && ![.away, .preparing, .locked, .macLocked, .notPaired, .developerModeOff].contains(kind) }
    /// Put right on the device, on Apple's side or by time, where DuoLoader doesn't see it happen. So it looks again by itself.
    var canEndElsewhere: Bool { [.notPaired, .developerModeOff, .deviceFull, .tooManyApps, .needsNewerSystem, .tooManyAppIDs, .tooManyDevices].contains(kind) }

    public static func withoutPrivateDetails(_ text: String) -> String {
        var text = text
        for (pattern, instead) in [
            (#"[\w.+-]+@[\w-]+\.[\w.]+"#, "(email)"),
            (#"(Apple Development: |iPhone Developer: |Apple Distribution: )[^\n"]*"#, "$1(name)"),
            (#"\b[0-9A-Fa-f]{8}(-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}\b"#, "(id)"),
            (#"\b[0-9A-F]{8}-[0-9A-F]{16}\b"#, "(id)"),
            (#"\b[0-9A-Fa-f]{40}\b"#, "(id)"),
            (#"(?i)(team|teams)(,? including)? ["'“][^"'”]*["'”]"#, "$1 (name)"),
            (#"\b(?=[A-Z0-9]*[0-9])(?=[A-Z0-9]*[A-Z])[A-Z0-9]{10}\b"#, "(team)"),
            (#"/Users/[^/\s"']+"#, "~"),
        ] { text = text.replacingOccurrences(of: pattern, with: instead, options: .regularExpression) }
        let lines = text.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let telling = lines.filter { $0.range(of: #"(?i)error|fail|denied|locked|unable|not |maximum|expired|reject"#, options: .regularExpression) != nil }
        return String((telling.isEmpty ? lines : telling).prefix(12).joined(separator: "\n").prefix(1600))
    }

    // MARK: Reading what Apple's tools said

    private static func has(_ text: String, _ any: String...) -> Bool { any.contains { text.range(of: $0, options: .caseInsensitive) != nil } }

    /// From `devicectl`.
    static func fromDevice(_ said: String) -> Trouble {
        let kind: Kind =
            if has(said, "MismatchedApplicationIdentifierEntitlement", "application-identifier entitlement string", "entitlement does not match that of the installed", "rejecting upgrade") { .wouldErase }
            else if has(said, "maximum number of apps", "maximum number of installed apps", "free developer profile", "free development profile") { .tooManyApps }
            else if has(said, "developer mode") { .developerModeOff }
            else if has(said, "is busy", "preparing", "not ready", "developer disk image") && !has(said, "locked") { .preparing }
            else if has(said, "DeviceLocked", "device is locked", "could not be, unlocked", "passcode", "is locked", "unlock ") { .locked }
            else if has(said, "not paired", "must be paired", "pairing", "trust this computer") { .notPaired }
            else if has(said, "insufficient storage", "InsufficientStorage", "not enough storage", "no space left", "not enough space") { .deviceFull }
            else if has(said, "OSVersionTooLow", "requires a newer version", "minimum OS", "MinimumOSVersion") { .needsNewerSystem }
            else if has(said, "DeviceFamilyNotSupported", "not built for this device") { .wrongDevice }
            else if has(said, "disconnected", "not connected", "connection", "timed out", "timeout", "could not be found", "not found", "unreachable", "unavailable", "gave up after", "tunnel") { .away }
            else { .unknown }
        return Trouble(kind, technical: said)
    }

    /// From `xcodebuild`, `codesign` and `security`.
    static func fromXcode(_ said: String, macLocked: Bool) -> Trouble {
        var about: String?
        let kind: Kind
        if has(said, "command line tools instance", "requires Xcode", "no such file or directory: xcodebuild", "xcode-select: error") { kind = .noXcode }
        else if has(said, "license agreements", "xcodebuild -license") { kind = .xcodeLicence }
        else if has(said, "first launch", "runFirstLaunch") { kind = .xcodeSetup }
        else if has(said, "maximum App ID limit", "App IDs every 7 days") { kind = .tooManyAppIDs }
        else if has(said, "maximum number of registered") { kind = .tooManyDevices }
        else if let found = said.range(of: #"do(es)? not support the .*? capabilit"#, options: .regularExpression) {
            kind = .capability
            about = String(said[found]).replacingOccurrences(of: #"do(es)? not support the | capabilit"#, with: "", options: .regularExpression)
        }
        else if has(said, "cannot be registered to your development team", "is not available. Please enter a different", "bundle identifier is not available") { kind = .bundleIDTaken }
        else if has(said, "PLA Update", "Program License Agreement", "latest license agreement") { kind = .agreement }
        else if has(said, "private key is not installed") { kind = .noPrivateKey }
        // Xcode is reported to lose the account while the Mac is locked. That isn't a reason to send anyone to sign in.
        else if has(said, "No Accounts", "No Account for Team", "session has expired", "Unable to log in", "Invalid credentials", "authentication", "sign in") { kind = macLocked ? .macLocked : .signedOut }
        // Nobody answered macOS's question about the signing key, which is what makes signing take forever.
        else if has(said, "gave up after") { kind = macLocked ? .macLocked : .keychain }
        else if has(said, "errSecInternalComponent", "User canceled", "interaction is not allowed", "errSecAuthFailed") { kind = macLocked ? .macLocked : .keychain }
        else if has(said, "is not installed. Please download", "platform is not installed", "Components settings", "SDK \"iphoneos\" cannot be located") { kind = .noPlatform }
        // It was asked to build for one device, and that device didn't answer or isn't ready.
        else if has(said, "is busy", "preparing", "not ready") { kind = .preparing }
        else if has(said, "Unable to find a destination", "Unable to find a device", "Found no destinations") { kind = .away }
        else if has(said, "NSURLErrorDomain", "Internet connection", "network connection", "could not connect to the server", "request timed out") { kind = .offline }
        else { kind = macLocked ? .macLocked : .unknown }
        return Trouble(kind, about: about, technical: said)
    }
}
