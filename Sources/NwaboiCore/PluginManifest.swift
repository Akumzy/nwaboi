import Foundation

public struct PluginManifest: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let version: String
    public let apiVersion: String
    public let entrypoint: String
    public let permissions: [PluginPermission]
    public let tools: [PluginToolManifest]
    public let signature: PluginSignature?

    public init(
        id: String,
        name: String,
        version: String,
        apiVersion: String = "0.1",
        entrypoint: String,
        permissions: [PluginPermission],
        tools: [PluginToolManifest],
        signature: PluginSignature? = nil
    ) {
        self.id = id
        self.name = name
        self.version = version
        self.apiVersion = apiVersion
        self.entrypoint = entrypoint
        self.permissions = permissions
        self.tools = tools
        self.signature = signature
    }
}

public struct PluginSignature: Codable, Equatable, Sendable {
    public let algorithm: String
    public let keyID: String
    public let value: String

    public init(algorithm: String, keyID: String, value: String) {
        self.algorithm = algorithm
        self.keyID = keyID
        self.value = value
    }
}

public struct TrustedPluginPublisher: Codable, Identifiable, Equatable, Sendable {
    public var id: String { keyID }

    public let keyID: String
    public let displayName: String
    public let publicKeyBase64: String

    public init(keyID: String, displayName: String, publicKeyBase64: String) {
        self.keyID = keyID
        self.displayName = displayName
        self.publicKeyBase64 = publicKeyBase64
    }
}

public enum PluginPermission: String, Codable, Equatable, Sendable {
    case readCurrentApp = "read_current_app"
    case readAccessibilityTree = "read_accessibility_tree"
    case readScreen = "read_screen"
    case setTextFields = "set_text_fields"
    case click = "click"
    case network = "network"
    case secrets = "secrets"

    public var isSensitive: Bool {
        switch self {
        case .setTextFields, .click, .network, .secrets:
            return true
        case .readCurrentApp, .readAccessibilityTree, .readScreen:
            return false
        }
    }

    public var displayName: String {
        switch self {
        case .readCurrentApp:
            return "Read current app"
        case .readAccessibilityTree:
            return "Read accessibility tree"
        case .readScreen:
            return "Read screen"
        case .setTextFields:
            return "Set text fields"
        case .click:
            return "Click controls"
        case .network:
            return "Network access"
        case .secrets:
            return "Use secrets"
        }
    }

    public var reviewDescription: String {
        switch self {
        case .readCurrentApp:
            return "Can identify the active application."
        case .readAccessibilityTree:
            return "Can inspect accessible UI labels and values."
        case .readScreen:
            return "Can request screen capture context."
        case .setTextFields:
            return "Can change text fields after confirmation."
        case .click:
            return "Can click UI controls after confirmation."
        case .network:
            return "Can make external network requests after confirmation."
        case .secrets:
            return "Can request configured secrets after confirmation."
        }
    }
}

public struct PluginToolManifest: Codable, Identifiable, Equatable, Sendable {
    public var id: String { name }

    public let name: String
    public let description: String
    public let requiresConfirmation: Bool
    public let inputSchema: [String: String]

    public init(name: String, description: String, requiresConfirmation: Bool, inputSchema: [String: String]) {
        self.name = name
        self.description = description
        self.requiresConfirmation = requiresConfirmation
        self.inputSchema = inputSchema
    }
}

public enum PluginManifestValidationError: Error, Equatable, CustomStringConvertible, Sendable {
    case emptyField(String)
    case invalidIdentifier(String)
    case unsupportedAPIVersion(String)
    case noTools
    case duplicateToolName(String)
    case sensitivePermissionRequiresConfirmedTool(PluginPermission)

    public var description: String {
        switch self {
        case .emptyField(let field):
            return "\(field) is required."
        case .invalidIdentifier(let identifier):
            return "Invalid plugin identifier: \(identifier)."
        case .unsupportedAPIVersion(let version):
            return "Unsupported plugin API version: \(version)."
        case .noTools:
            return "At least one tool is required."
        case .duplicateToolName(let name):
            return "Duplicate tool name: \(name)."
        case .sensitivePermissionRequiresConfirmedTool(let permission):
            return "Sensitive permission \(permission.rawValue) requires at least one confirmed tool."
        }
    }
}

public enum PluginManifestValidator {
    private static let supportedAPIVersions = Set(["0.1"])

    public static func validate(_ manifest: PluginManifest) -> [PluginManifestValidationError] {
        var errors: [PluginManifestValidationError] = []

        if manifest.id.trimmed.isEmpty {
            errors.append(.emptyField("id"))
        } else if isValidIdentifier(manifest.id) == false {
            errors.append(.invalidIdentifier(manifest.id))
        }

        if manifest.name.trimmed.isEmpty {
            errors.append(.emptyField("name"))
        }

        if manifest.version.trimmed.isEmpty {
            errors.append(.emptyField("version"))
        }

        if manifest.apiVersion.trimmed.isEmpty {
            errors.append(.emptyField("apiVersion"))
        } else if supportedAPIVersions.contains(manifest.apiVersion) == false {
            errors.append(.unsupportedAPIVersion(manifest.apiVersion))
        }

        if manifest.entrypoint.trimmed.isEmpty {
            errors.append(.emptyField("entrypoint"))
        }

        if let signature = manifest.signature {
            if signature.algorithm.trimmed.isEmpty {
                errors.append(.emptyField("signature.algorithm"))
            }
            if signature.keyID.trimmed.isEmpty {
                errors.append(.emptyField("signature.keyID"))
            }
            if signature.value.trimmed.isEmpty {
                errors.append(.emptyField("signature.value"))
            }
        }

        if manifest.tools.isEmpty {
            errors.append(.noTools)
        }

        var seenToolNames = Set<String>()
        for tool in manifest.tools {
            if tool.name.trimmed.isEmpty {
                errors.append(.emptyField("tools.name"))
            }

            if tool.description.trimmed.isEmpty {
                errors.append(.emptyField("tools.description"))
            }

            if seenToolNames.contains(tool.name) {
                errors.append(.duplicateToolName(tool.name))
            }
            seenToolNames.insert(tool.name)
        }

        for permission in manifest.permissions where permission.isSensitive {
            if manifest.tools.contains(where: \.requiresConfirmation) == false {
                errors.append(.sensitivePermissionRequiresConfirmedTool(permission))
            }
        }

        return errors
    }

    public static func isValid(_ manifest: PluginManifest) -> Bool {
        validate(manifest).isEmpty
    }

    private static func isValidIdentifier(_ identifier: String) -> Bool {
        let pattern = #"^[a-z0-9][a-z0-9-]{1,62}[a-z0-9]$"#
        return identifier.range(of: pattern, options: .regularExpression) != nil
    }
}

private extension String {
    var trimmed: String {
        trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

public extension PluginManifest {
    func signingPayloadData() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(PluginManifestSigningPayload(manifest: self))
    }
}

private struct PluginManifestSigningPayload: Codable, Equatable {
    let id: String
    let name: String
    let version: String
    let apiVersion: String
    let entrypoint: String
    let permissions: [PluginPermission]
    let tools: [PluginToolManifest]

    init(manifest: PluginManifest) {
        self.id = manifest.id
        self.name = manifest.name
        self.version = manifest.version
        self.apiVersion = manifest.apiVersion
        self.entrypoint = manifest.entrypoint
        self.permissions = manifest.permissions
        self.tools = manifest.tools
    }
}
