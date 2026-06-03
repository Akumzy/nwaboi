import Foundation

public struct PluginExecutionRequest: Codable, Equatable, Sendable {
    public let manifest: PluginManifest
    public let toolName: String
    public let input: [String: String]
    public let pluginApproved: Bool
    public let confirmationGranted: Bool
    public let externalExecutionEnabled: Bool

    public init(
        manifest: PluginManifest,
        toolName: String,
        input: [String: String] = [:],
        pluginApproved: Bool,
        confirmationGranted: Bool,
        externalExecutionEnabled: Bool = false
    ) {
        self.manifest = manifest
        self.toolName = toolName
        self.input = input
        self.pluginApproved = pluginApproved
        self.confirmationGranted = confirmationGranted
        self.externalExecutionEnabled = externalExecutionEnabled
    }
}

public struct PluginExecutionDecision: Codable, Equatable, Sendable {
    public enum Status: String, Codable, Equatable, Sendable {
        case allowed
        case denied
    }

    public let status: Status
    public let reason: String
    public let pluginID: String
    public let toolName: String
    public let requiresConfirmation: Bool
    public let sensitivePermissions: [PluginPermission]

    public init(
        status: Status,
        reason: String,
        pluginID: String,
        toolName: String,
        requiresConfirmation: Bool,
        sensitivePermissions: [PluginPermission]
    ) {
        self.status = status
        self.reason = reason
        self.pluginID = pluginID
        self.toolName = toolName
        self.requiresConfirmation = requiresConfirmation
        self.sensitivePermissions = sensitivePermissions
    }
}

public enum PluginExecutionPolicy {
    public static func decide(_ request: PluginExecutionRequest) -> PluginExecutionDecision {
        let sensitivePermissions = request.manifest.permissions.filter(\.isSensitive)

        func denied(_ reason: String, requiresConfirmation: Bool = false) -> PluginExecutionDecision {
            PluginExecutionDecision(
                status: .denied,
                reason: reason,
                pluginID: request.manifest.id,
                toolName: request.toolName,
                requiresConfirmation: requiresConfirmation,
                sensitivePermissions: sensitivePermissions
            )
        }

        let validationErrors = PluginManifestValidator.validate(request.manifest)
        guard validationErrors.isEmpty else {
            return denied(validationErrors.map(\.description).joined(separator: " "))
        }

        guard request.pluginApproved else {
            return denied("Plugin is not approved.")
        }

        guard let tool = request.manifest.tools.first(where: { $0.name == request.toolName }) else {
            return denied("Tool is not declared by the plugin.")
        }

        guard tool.requiresConfirmation == false || request.confirmationGranted else {
            return denied("Tool requires explicit confirmation.", requiresConfirmation: true)
        }

        guard request.externalExecutionEnabled else {
            return denied("External plugin execution is disabled in this build.", requiresConfirmation: tool.requiresConfirmation)
        }

        return PluginExecutionDecision(
            status: .allowed,
            reason: "Plugin tool is approved for out-of-process execution.",
            pluginID: request.manifest.id,
            toolName: request.toolName,
            requiresConfirmation: tool.requiresConfirmation,
            sensitivePermissions: sensitivePermissions
        )
    }
}
