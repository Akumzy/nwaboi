import CryptoKit
import Foundation

public enum PluginTrustMode: String, Equatable, Sendable {
    case localDevelopment
    case requireVerifiedSignature
}

public enum PluginTrustStatus: Equatable, Sendable {
    case bundledLocal
    case unsignedLocal
    case signaturePresentUnverified
    case verifiedSignature(keyID: String)
    case rejectedUnsigned
    case rejectedUnverifiedSignature

    public var isApprovable: Bool {
        switch self {
        case .bundledLocal, .unsignedLocal, .signaturePresentUnverified, .verifiedSignature:
            return true
        case .rejectedUnsigned, .rejectedUnverifiedSignature:
            return false
        }
    }

    public var displayName: String {
        switch self {
        case .bundledLocal:
            return "Bundled local"
        case .unsignedLocal:
            return "Unsigned local"
        case .signaturePresentUnverified:
            return "Signature unverified"
        case .verifiedSignature:
            return "Signature verified"
        case .rejectedUnsigned:
            return "Rejected unsigned"
        case .rejectedUnverifiedSignature:
            return "Rejected unverified"
        }
    }

    public var reviewDescription: String {
        switch self {
        case .bundledLocal:
            return "Packaged with Nwaboi and still requires explicit approval."
        case .unsignedLocal:
            return "Local manifest without a verified publisher signature. Allowed only in development mode."
        case .signaturePresentUnverified:
            return "Manifest declares a signature, but no verifier is configured yet. Allowed only in development mode."
        case .verifiedSignature(let keyID):
            return "Manifest signature is verified against trusted publisher key \(keyID)."
        case .rejectedUnsigned:
            return "Production trust mode requires a verified publisher signature."
        case .rejectedUnverifiedSignature:
            return "Production trust mode rejected this plugin because its signature cannot be verified."
        }
    }
}

public enum PluginTrustPolicy {
    public static func assess(
        _ manifest: PluginManifest,
        mode: PluginTrustMode,
        isBundled: Bool = true,
        trustedPublishers: [TrustedPluginPublisher] = []
    ) -> PluginTrustStatus {
        if let verifiedKeyID = verifiedPublisherKeyID(for: manifest, trustedPublishers: trustedPublishers) {
            return .verifiedSignature(keyID: verifiedKeyID)
        }

        switch mode {
        case .localDevelopment:
            if isBundled {
                return .bundledLocal
            }
            return manifest.signature == nil ? .unsignedLocal : .signaturePresentUnverified
        case .requireVerifiedSignature:
            return manifest.signature == nil ? .rejectedUnsigned : .rejectedUnverifiedSignature
        }
    }

    public static func verifiedPublisherKeyID(
        for manifest: PluginManifest,
        trustedPublishers: [TrustedPluginPublisher]
    ) -> String? {
        guard let signature = manifest.signature else { return nil }
        guard signature.algorithm.lowercased() == "ed25519" else { return nil }
        guard let publisher = trustedPublishers.first(where: { $0.keyID == signature.keyID }) else { return nil }
        guard let publicKeyData = Data(base64Encoded: publisher.publicKeyBase64) else { return nil }
        guard let signatureData = Data(base64Encoded: signature.value) else { return nil }
        guard let payload = try? manifest.signingPayloadData() else { return nil }

        do {
            let publicKey = try Curve25519.Signing.PublicKey(rawRepresentation: publicKeyData)
            return publicKey.isValidSignature(signatureData, for: payload) ? publisher.keyID : nil
        } catch {
            return nil
        }
    }
}
