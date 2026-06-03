import Testing
@testable import NwaboiCore

@Test func validManifestPassesValidation() {
    let manifest = PluginManifest(
        id: "form-filler",
        name: "Form Filler",
        version: "0.1.0",
        entrypoint: "index.js",
        permissions: [.readCurrentApp, .setTextFields],
        tools: [
            PluginToolManifest(
                name: "apply_form_fill",
                description: "Apply visible form fill plan.",
                requiresConfirmation: true,
                inputSchema: ["planId": "string"]
            )
        ]
    )

    #expect(PluginManifestValidator.validate(manifest).isEmpty)
}

@Test func sensitivePermissionsRequireConfirmedTool() {
    let manifest = PluginManifest(
        id: "clicker",
        name: "Clicker",
        version: "0.1.0",
        entrypoint: "index.js",
        permissions: [.click],
        tools: [
            PluginToolManifest(
                name: "click_button",
                description: "Click a button.",
                requiresConfirmation: false,
                inputSchema: [:]
            )
        ]
    )

    #expect(PluginManifestValidator.validate(manifest).contains(.sensitivePermissionRequiresConfirmedTool(.click)))
}

@Test func duplicateToolNamesAreRejected() {
    let tool = PluginToolManifest(
        name: "read",
        description: "Read context.",
        requiresConfirmation: false,
        inputSchema: [:]
    )
    let manifest = PluginManifest(
        id: "reader",
        name: "Reader",
        version: "0.1.0",
        entrypoint: "index.js",
        permissions: [.readCurrentApp],
        tools: [tool, tool]
    )

    #expect(PluginManifestValidator.validate(manifest).contains(.duplicateToolName("read")))
}

@Test func unsupportedPluginAPIVersionIsRejected() {
    let manifest = PluginManifest(
        id: "reader",
        name: "Reader",
        version: "0.1.0",
        apiVersion: "9.9",
        entrypoint: "index.js",
        permissions: [.readCurrentApp],
        tools: [
            PluginToolManifest(
                name: "read",
                description: "Read context.",
                requiresConfirmation: false,
                inputSchema: [:]
            )
        ]
    )

    #expect(PluginManifestValidator.validate(manifest).contains(.unsupportedAPIVersion("9.9")))
}

@Test func emptySignatureFieldsAreRejected() {
    let manifest = PluginManifest(
        id: "reader",
        name: "Reader",
        version: "0.1.0",
        entrypoint: "index.js",
        permissions: [.readCurrentApp],
        tools: [
            PluginToolManifest(
                name: "read",
                description: "Read context.",
                requiresConfirmation: false,
                inputSchema: [:]
            )
        ],
        signature: PluginSignature(algorithm: "", keyID: "local", value: "")
    )

    let errors = PluginManifestValidator.validate(manifest)

    #expect(errors.contains(.emptyField("signature.algorithm")))
    #expect(errors.contains(.emptyField("signature.value")))
}
