import Foundation

/// Gives the key's password back when its owner touches the reader, so that it's typed only once.
public protocol Finger: Sendable {
    /// Whether this Mac has a reader that knows a finger, and can be reached: not under a closed lid.
    var isThere: Bool { get }
    /// Locks the password, so that only this Mac and this finger can open it.
    func lock(_ password: String) throws -> Data
    /// Asks for a touch, every time. "DuoSign is trying to", then the reason.
    func open(_ locked: Data, to reason: String) async -> Touch
}

public enum Touch: Equatable, Sendable {
    case password(String), cancelled, usePassword
    /// It can't be opened any more, such as after a finger was added to this Mac.
    case lost
}

#if canImport(LocalAuthentication)
import CryptoKit
import LocalAuthentication

/// The password is locked with a key that the Mac's Secure Enclave made and never gives out. The enclave uses it only right after a touch
/// by one of the fingers that this Mac knew at the time. A copy of the file is worth nothing on another Mac.
public struct TouchID: Finger {
    public init() {}
    public var isThere: Bool { SecureEnclave.isAvailable && LAContext().canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) }

    public func lock(_ password: String) throws -> Data {
        guard let rule = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenUnlockedThisDeviceOnly, [.privateKeyUsage, .biometryCurrentSet], nil) else { throw CocoaError(.featureUnsupported) }
        let key = try SecureEnclave.P256.KeyAgreement.PrivateKey(accessControl: rule)
        return try JSONEncoder().encode(Locked(password, for: key.publicKey, held: key.dataRepresentation))
    }

    public func open(_ locked: Data, to reason: String) async -> Touch {
        guard let locked = try? JSONDecoder().decode(Locked.self, from: locked) else { return .lost }
        let context = LAContext()
        context.localizedFallbackTitle = "Use Password"
        do { _ = try await context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: reason) }
        catch let error as LAError where [.userCancel, .appCancel, .systemCancel].contains(error.code) { return .cancelled }
        catch { return .usePassword }
        do {
            let key = try SecureEnclave.P256.KeyAgreement.PrivateKey(dataRepresentation: locked.held, authenticationContext: context)
            return .password(try locked.open { try key.sharedSecretFromKeyAgreement(with: $0) })
        } catch { return .lost }
    }
}

/// A password that only the owner of a P-256 key can read.
struct Locked: Codable {
    /// What the enclave needs to find its key again. It means nothing to anyone else.
    var held: Data
    var with: Data, sealed: Data

    init(_ password: String, for owner: P256.KeyAgreement.PublicKey, held: Data) throws {
        let once = P256.KeyAgreement.PrivateKey()
        self.held = held; with = once.publicKey.rawRepresentation
        sealed = try ChaChaPoly.seal(Data(password.utf8), using: Self.key(once.sharedSecretFromKeyAgreement(with: owner))).combined
    }
    func open(_ agree: (P256.KeyAgreement.PublicKey) throws -> SharedSecret) throws -> String {
        let shared = try agree(P256.KeyAgreement.PublicKey(rawRepresentation: with))
        return String(decoding: try ChaChaPoly.open(ChaChaPoly.SealedBox(combined: sealed), using: Self.key(shared)), as: UTF8.self)
    }
    private static func key(_ shared: SharedSecret) -> SymmetricKey {
        shared.hkdfDerivedSymmetricKey(using: SHA256.self, salt: Data(), sharedInfo: Data("DuoSign password".utf8), outputByteCount: 32)
    }
}
#endif
