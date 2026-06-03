import Foundation
import Testing
@testable import NwaboiCore

@Test func pluginApprovalStoreApprovesMatchingManifestOnly() throws {
    let fileURL = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString)
        .appendingPathComponent("plugin-approvals.json")
    let store = PluginApprovalStore(fileURL: fileURL)
    let manifest = PluginManifest(
        id: "form-filler",
        name: "Form Filler",
        version: "0.1.0",
        entrypoint: "index.js",
        permissions: [.readCurrentApp, .setTextFields],
        tools: [
            PluginToolManifest(name: "apply", description: "Apply", requiresConfirmation: true, inputSchema: [:])
        ]
    )

    try store.approve(manifest, now: Date(timeIntervalSince1970: 2_000_000))

    #expect(try store.approvedPluginIDs(for: [manifest]) == ["form-filler"])
}

@Test func pluginApprovalStoreRequiresVersionAndPermissionMatch() throws {
    let fileURL = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString)
        .appendingPathComponent("plugin-approvals.json")
    let store = PluginApprovalStore(fileURL: fileURL)
    let manifest = PluginManifest(
        id: "form-filler",
        name: "Form Filler",
        version: "0.1.0",
        entrypoint: "index.js",
        permissions: [.readCurrentApp],
        tools: [
            PluginToolManifest(name: "preview", description: "Preview", requiresConfirmation: false, inputSchema: [:])
        ]
    )
    let changedManifest = PluginManifest(
        id: "form-filler",
        name: "Form Filler",
        version: "0.2.0",
        entrypoint: "index.js",
        permissions: [.readCurrentApp, .readScreen],
        tools: manifest.tools
    )

    try store.approve(manifest)

    #expect(try store.approvedPluginIDs(for: [changedManifest]).isEmpty)
}

@Test func pluginApprovalStoreRequiresManifestFingerprintMatch() throws {
    let fileURL = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString)
        .appendingPathComponent("plugin-approvals.json")
    let store = PluginApprovalStore(fileURL: fileURL)
    let manifest = PluginManifest(
        id: "form-filler",
        name: "Form Filler",
        version: "0.1.0",
        entrypoint: "index.js",
        permissions: [.readCurrentApp],
        tools: [
            PluginToolManifest(name: "preview", description: "Preview", requiresConfirmation: false, inputSchema: [:])
        ]
    )
    let changedManifest = PluginManifest(
        id: manifest.id,
        name: manifest.name,
        version: manifest.version,
        entrypoint: "changed.js",
        permissions: manifest.permissions,
        tools: [
            PluginToolManifest(name: "preview", description: "Changed preview behavior", requiresConfirmation: false, inputSchema: [:])
        ]
    )

    try store.approve(manifest)

    #expect(manifest.fingerprint != changedManifest.fingerprint)
    #expect(try store.approvedPluginIDs(for: [changedManifest]).isEmpty)
}

@Test func pluginManifestFingerprintIsStable() {
    let manifest = PluginManifest(
        id: "form-filler",
        name: "Form Filler",
        version: "0.1.0",
        entrypoint: "index.js",
        permissions: [.readCurrentApp],
        tools: [
            PluginToolManifest(name: "preview", description: "Preview", requiresConfirmation: false, inputSchema: [:])
        ]
    )

    #expect(manifest.fingerprint == manifest.fingerprint)
    #expect(manifest.shortFingerprint.count == 12)
}

@Test func pluginApprovalStoreRevokesApproval() throws {
    let fileURL = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString)
        .appendingPathComponent("plugin-approvals.json")
    let store = PluginApprovalStore(fileURL: fileURL)
    let manifest = PluginManifest(
        id: "form-filler",
        name: "Form Filler",
        version: "0.1.0",
        entrypoint: "index.js",
        permissions: [.readCurrentApp],
        tools: [
            PluginToolManifest(name: "preview", description: "Preview", requiresConfirmation: false, inputSchema: [:])
        ]
    )

    try store.approve(manifest)
    try store.revoke(pluginID: manifest.id)

    #expect(try store.approvedPluginIDs(for: [manifest]).isEmpty)
}
