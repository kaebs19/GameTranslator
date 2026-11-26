import CryptoKit
import Foundation

/// Proof of pairing without ever sending a secret. Mirrored in `TVApps/android/.../Crypto.kt`.
///
/// - Pairing: the TV shows a code (in its QR, or 6 digits). The phone proves it has it with
///   `HMAC(code, "pair" + nonce + phoneID)`, and both sides keep `HMAC(code, "secret" + nonce + phoneID)`.
/// - Later connections: `HMAC(secret, "auth" + nonce + phoneID)` with a new nonce each time.
/// A 6-digit code seen by someone recording the pairing on the same network could be guessed offline;
/// the QR code holds a 128-bit code instead.
nonisolated enum TVCrypto {
    static func pairingProof(code: String, nonce: Data, phoneID: String) -> Data {
        mac(key: Data(code.utf8), label: "pair", nonce: nonce, phoneID: phoneID)
    }

    static func sharedSecret(code: String, nonce: Data, phoneID: String) -> Data {
        mac(key: Data(code.utf8), label: "secret", nonce: nonce, phoneID: phoneID)
    }

    static func authProof(secret: Data, nonce: Data, phoneID: String) -> Data {
        mac(key: secret, label: "auth", nonce: nonce, phoneID: phoneID)
    }

    private static func mac(key: Data, label: String, nonce: Data, phoneID: String) -> Data {
        let message = Data(label.utf8) + nonce + Data(phoneID.utf8)
        return Data(HMAC<SHA256>.authenticationCode(for: message, using: SymmetricKey(data: key)))
    }
}
