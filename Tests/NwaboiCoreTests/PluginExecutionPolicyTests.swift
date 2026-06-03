import Testing
@testable import NwaboiCore

@Test func pluginExecutionPolicyDeniesUnapprovedPlugin() {
    let request = PluginExecutionRequest(
        manifest: executionManifest(),
        toolName: "preview",
        pluginApproved: false,
        confirmationGranted: false,
        externalExecutionEnabled: true
    )

    let decision = PluginExecutionPolicy.decide(request)

    #expect(decision.status == .denied)
    #expect(decision.reason == "Plugin is not approved.")
}

@Test func pluginExecutionPolicyDeniesUndeclaredTool() {
    let request = PluginExecutionRequest(
        manifest: executionManifest(),
        toolName: "missing",
        pluginApproved: true,
        confirmationGranted: false,
        externalExecutionEnabled: true
    )

    let decision = PluginExecutionPolicy.decide(request)

    #expect(decision.status == .denied)
    #expect(decision.reason == "Tool is not declared by the plugin.")
}

@Test func pluginExecutionPolicyRequiresConfirmationForConfirmedTool() {
    let request = PluginExecutionRequest(
        manifest: executionManifest(),
        toolName: "apply",
        pluginApproved: true,
        confirmationGranted: false,
        externalExecutionEnabled: true
    )

    let decision = PluginExecutionPolicy.decide(request)

    #expect(decision.status == .denied)
    #expect(decision.requiresConfirmation == true)
    #expect(decision.reason == "Tool requires explicit confirmation.")
}

@Test func pluginExecutionPolicyFailsClosedWhenExternalExecutionIsDisabled() {
    let request = PluginExecutionRequest(
        manifest: executionManifest(),
        toolName: "apply",
        pluginApproved: true,
        confirmationGranted: true,
        externalExecutionEnabled: false
    )

    let decision = PluginExecutionPolicy.decide(request)

    #expect(decision.status == .denied)
    #expect(decision.reason == "External plugin execution is disabled in this build.")
}

@Test func pluginExecutionPolicyAllowsApprovedConfirmedToolWhenExecutionIsExplicitlyEnabled() {
    let request = PluginExecutionRequest(
        manifest: executionManifest(),
        toolName: "apply",
        pluginApproved: true,
        confirmationGranted: true,
        externalExecutionEnabled: true
    )

    let decision = PluginExecutionPolicy.decide(request)

    #expect(decision.status == .allowed)
    #expect(decision.sensitivePermissions == [.setTextFields])
}

private func executionManifest() -> PluginManifest {
    PluginManifest(
        id: "form-filler",
        name: "Form Filler",
        version: "0.1.0",
        entrypoint: "index.js",
        permissions: [.readCurrentApp, .setTextFields],
        tools: [
            PluginToolManifest(
                name: "preview",
                description: "Preview.",
                requiresConfirmation: false,
                inputSchema: [:]
            ),
            PluginToolManifest(
                name: "apply",
                description: "Apply.",
                requiresConfirmation: true,
                inputSchema: [:]
            )
        ]
    )
}
