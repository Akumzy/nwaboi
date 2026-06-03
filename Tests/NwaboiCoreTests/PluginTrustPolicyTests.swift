import CryptoKit
import Foundation
import Testing
@testable import NwaboiCore

@Test func bundledUnsignedPluginIsAllowedOnlyInLocalDevelopmentMode() {
    let manifest = PluginManifest(
        id: "form-filler",
        name: "Form Filler",
        version: "0.1.0",
        entrypoint: "index.js",
        permissions: [.readCurrentApp],
        tools: [
            PluginToolManifest(
                name: "preview",
                description: "Preview.",
                requiresConfirmation: false,
                inputSchema: [:]
            )
        ]
    )

    #expect(PluginTrustPolicy.assess(manifest, mode: .localDevelopment, isBundled: true) == .bundledLocal)
    #expect(PluginTrustPolicy.assess(manifest, mode: .requireVerifiedSignature, isBundled: true) == .rejectedUnsigned)
}

@Test func unverifiedSignatureIsRejectedInStrictTrustMode() {
    let manifest = PluginManifest(
        id: "signed-reader",
        name: "Signed Reader",
        version: "0.1.0",
        entrypoint: "index.js",
        permissions: [.readCurrentApp],
        tools: [
            PluginToolManifest(
                name: "read",
                description: "Read.",
                requiresConfirmation: false,
                inputSchema: [:]
            )
        ],
        signature: PluginSignature(algorithm: "ed25519", keyID: "publisher", value: "signature")
    )

    #expect(PluginTrustPolicy.assess(manifest, mode: .localDevelopment, isBundled: false) == .signaturePresentUnverified)
    #expect(PluginTrustPolicy.assess(manifest, mode: .requireVerifiedSignature, isBundled: false) == .rejectedUnverifiedSignature)
}

@Test func validEd25519SignatureIsApprovedInStrictTrustMode() throws {
    let privateKey = Curve25519.Signing.PrivateKey()
    let publicKeyBase64 = privateKey.publicKey.rawRepresentation.base64EncodedString()
    let unsignedManifest = PluginManifest(
        id: "signed-reader",
        name: "Signed Reader",
        version: "0.1.0",
        entrypoint: "index.js",
        permissions: [.readCurrentApp],
        tools: [
            PluginToolManifest(
                name: "read",
                description: "Read.",
                requiresConfirmation: false,
                inputSchema: [:]
            )
        ]
    )
    let signature = try privateKey.signature(for: unsignedManifest.signingPayloadData()).base64EncodedString()
    let signedManifest = PluginManifest(
        id: unsignedManifest.id,
        name: unsignedManifest.name,
        version: unsignedManifest.version,
        entrypoint: unsignedManifest.entrypoint,
        permissions: unsignedManifest.permissions,
        tools: unsignedManifest.tools,
        signature: PluginSignature(algorithm: "ed25519", keyID: "publisher", value: signature)
    )
    let publisher = TrustedPluginPublisher(keyID: "publisher", displayName: "Publisher", publicKeyBase64: publicKeyBase64)

    #expect(PluginTrustPolicy.verifiedPublisherKeyID(for: signedManifest, trustedPublishers: [publisher]) == "publisher")
    #expect(PluginTrustPolicy.assess(signedManifest, mode: .requireVerifiedSignature, isBundled: false, trustedPublishers: [publisher]) == .verifiedSignature(keyID: "publisher"))
}

@Test func changedManifestInvalidatesEd25519Signature() throws {
    let privateKey = Curve25519.Signing.PrivateKey()
    let publicKeyBase64 = privateKey.publicKey.rawRepresentation.base64EncodedString()
    let originalManifest = PluginManifest(
        id: "signed-reader",
        name: "Signed Reader",
        version: "0.1.0",
        entrypoint: "index.js",
        permissions: [.readCurrentApp],
        tools: [
            PluginToolManifest(
                name: "read",
                description: "Read.",
                requiresConfirmation: false,
                inputSchema: [:]
            )
        ]
    )
    let signature = try privateKey.signature(for: originalManifest.signingPayloadData()).base64EncodedString()
    let changedManifest = PluginManifest(
        id: originalManifest.id,
        name: originalManifest.name,
        version: originalManifest.version,
        entrypoint: "changed.js",
        permissions: originalManifest.permissions,
        tools: originalManifest.tools,
        signature: PluginSignature(algorithm: "ed25519", keyID: "publisher", value: signature)
    )
    let publisher = TrustedPluginPublisher(keyID: "publisher", displayName: "Publisher", publicKeyBase64: publicKeyBase64)

    #expect(PluginTrustPolicy.verifiedPublisherKeyID(for: changedManifest, trustedPublishers: [publisher]) == nil)
    #expect(PluginTrustPolicy.assess(changedManifest, mode: .requireVerifiedSignature, isBundled: false, trustedPublishers: [publisher]) == .rejectedUnverifiedSignature)
}
