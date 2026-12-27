import CryptoKit
import Foundation

struct PremiumKeyInfo: Equatable {
    let days: Int
    let issuedAtSeconds: Int64
    let expiresAtSeconds: Int64
    let id: String
    let deviceIds: Set<String>
    let label: String
}

enum PremiumKeyError: LocalizedError {
    case message(String)

    var errorDescription: String? {
        switch self {
        case .message(let text): return text
        }
    }
}

/// Verifies the admin panel's signed `mkg://v2` / `mkg://v3` activation keys.
/// Payload: `v3|days|issuedAt|id|expiresAt|deviceIds|limit|label`
/// Signed by the panel's P-256 key (SHA256withECDSA, raw 64-byte signature).
enum PremiumKeyVerifier {
    private static let publicKeyBase64 = "MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAEBmlHpUlG0EnvQ6I/rDLt/MWDASji+zXDoj07oyON8wg4zfVJivIsz9s4rXBY0Eud92uy2/VoHaQPXPdFdlFu8w=="
    private static let maxPayloadBytes = 4096
    private static let maxDays = 3650
    private static let maxDeviceLimit = 10_000
    private static let maxClockSkewSeconds: Int64 = 300

    private static let publicKey: P256.Signing.PublicKey? = {
        guard let der = Data(base64Encoded: publicKeyBase64), der.count >= 65 else { return nil }
        // X.509 SubjectPublicKeyInfo ends with the 65-byte uncompressed point (0x04 || X || Y).
        return try? P256.Signing.PublicKey(x963Representation: Data(der.suffix(65)))
    }()

    static func verify(raw: String, deviceId: String, now: Date = Date()) throws -> PremiumKeyInfo {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard value.lowercased().hasPrefix("mkg://") else {
            throw PremiumKeyError.message("The key must start with mkg://")
        }
        let token = String(value.dropFirst("mkg://".count))
        let parts = token.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 3 else {
            throw PremiumKeyError.message("This is not a valid v2/v3 mkg:// Premium key.")
        }
        let version = parts[0].lowercased()
        guard version == "v2" || version == "v3" else {
            throw PremiumKeyError.message("This is not a valid v2/v3 mkg:// Premium key.")
        }

        guard let payload = decodeBase64URL(parts[1]), !payload.isEmpty, payload.count <= maxPayloadBytes else {
            throw PremiumKeyError.message("The key payload is invalid.")
        }
        guard let signature = decodeBase64URL(parts[2]), signature.count == 64 else {
            throw PremiumKeyError.message("The key signature is invalid.")
        }
        guard let key = publicKey else {
            throw PremiumKeyError.message("The Premium public key could not be loaded.")
        }
        guard let sig = try? P256.Signing.ECDSASignature(rawRepresentation: signature),
              key.isValidSignature(sig, for: payload) else {
            throw PremiumKeyError.message("The key signature is not from the MKG admin panel.")
        }

        guard let payloadText = String(data: payload, encoding: .utf8) else {
            throw PremiumKeyError.message("The key payload is invalid.")
        }
        let fields = payloadText.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        guard fields.count >= 6, fields[0].lowercased() == version else {
            throw PremiumKeyError.message("The key payload is invalid.")
        }
        let isV3 = version == "v3"
        if isV3 {
            guard fields.count >= 7, let limit = Int(fields[6]), (1...maxDeviceLimit).contains(limit) else {
                throw PremiumKeyError.message("The key has no valid device limit.")
            }
        }
        guard let days = Int(fields[1]), (1...maxDays).contains(days) else {
            throw PremiumKeyError.message("The key has no valid duration.")
        }
        guard let issuedAt = Int64(fields[2]) else {
            throw PremiumKeyError.message("The key has no valid issue time.")
        }
        let nowSeconds = Int64(now.timeIntervalSince1970)
        guard issuedAt <= nowSeconds + maxClockSkewSeconds else {
            throw PremiumKeyError.message("The key issue time is in the future.")
        }
        guard let expiresAt = Int64(fields[4]) else {
            throw PremiumKeyError.message("The key has no valid expiry.")
        }
        guard nowSeconds <= expiresAt else {
            throw PremiumKeyError.message("This Premium key has expired.")
        }

        let allowedDevices = Set(
            fields[5]
                .split(separator: ",")
                .map { normalize(String($0)) }
                .filter { !$0.isEmpty }
        )
        let currentDevice = normalize(deviceId)
        guard !currentDevice.isEmpty else {
            throw PremiumKeyError.message("Open Settings and copy this device's Device ID before activating.")
        }
        if !allowedDevices.isEmpty {
            guard allowedDevices.contains(currentDevice) else {
                throw PremiumKeyError.message("This key is for a different device.")
            }
        } else {
            guard isV3 else {
                throw PremiumKeyError.message("The key is not bound to a Device ID.")
            }
        }

        let id = fields[3].trimmingCharacters(in: .whitespacesAndNewlines)
        guard !id.isEmpty, id.count <= 64 else {
            throw PremiumKeyError.message("The key id is invalid.")
        }
        let labelStart = isV3 ? 7 : 6
        let label = fields.count > labelStart
            ? String(fields[labelStart...].joined(separator: "|").trimmingCharacters(in: .whitespacesAndNewlines).prefix(60))
            : ""

        return PremiumKeyInfo(
            days: days,
            issuedAtSeconds: issuedAt,
            expiresAtSeconds: expiresAt,
            id: id,
            deviceIds: allowedDevices,
            label: label
        )
    }

    private static func normalize(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private static func decodeBase64URL(_ value: String) -> Data? {
        var text = value
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let remainder = text.count % 4
        if remainder > 0 {
            text += String(repeating: "=", count: 4 - remainder)
        }
        return Data(base64Encoded: text)
    }
}
