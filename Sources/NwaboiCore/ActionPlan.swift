import Foundation

public struct ActionPlan: Identifiable, Codable, Equatable {
    public enum Kind: String, Codable, Equatable {
        case textFill
        case formFill
    }

    public enum Risk: String, Codable, Equatable {
        case low
        case medium
        case high
    }

    public let id: UUID
    public let kind: Kind
    public let title: String
    public let targetAppName: String?
    public let risk: Risk
    public let requiresConfirmation: Bool
    public let steps: [ActionPlanStep]
    public let createdAt: Date

    public init(
        id: UUID = UUID(),
        kind: Kind,
        title: String,
        targetAppName: String?,
        risk: Risk,
        requiresConfirmation: Bool = true,
        steps: [ActionPlanStep],
        createdAt: Date = Date()
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.targetAppName = targetAppName
        self.risk = risk
        self.requiresConfirmation = requiresConfirmation
        self.steps = steps
        self.createdAt = createdAt
    }

    public var executable: Bool {
        requiresConfirmation && steps.isEmpty == false
    }
}

public struct ActionPlanStep: Identifiable, Codable, Equatable {
    public enum Operation: String, Codable, Equatable {
        case setFocusedText
        case setFieldText
    }

    public let id: UUID
    public let operation: Operation
    public let label: String
    public let redactedValue: String
    public let metadata: [String: String]

    public init(
        id: UUID = UUID(),
        operation: Operation,
        label: String,
        redactedValue: String,
        metadata: [String: String] = [:]
    ) {
        self.id = id
        self.operation = operation
        self.label = label
        self.redactedValue = redactedValue
        self.metadata = metadata
    }
}

public enum ActionPlanFactory {
    public static func textFillPlan(value: String, targetAppName: String?) -> ActionPlan? {
        let trimmedValue = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmedValue.isEmpty == false else { return nil }

        return ActionPlan(
            kind: .textFill,
            title: "Fill focused field",
            targetAppName: targetAppName,
            risk: .medium,
            steps: [
                ActionPlanStep(
                    operation: .setFocusedText,
                    label: "Focused field",
                    redactedValue: redacted(trimmedValue),
                    metadata: ["characters": "\(trimmedValue.count)"]
                )
            ]
        )
    }

    public static func fieldFillPlan(value: String, fieldLabel: String, targetAppName: String?, source: String) -> ActionPlan? {
        let trimmedValue = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmedValue.isEmpty == false else { return nil }
        let trimmedLabel = fieldLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        let displayLabel = trimmedLabel.isEmpty ? "Target field" : trimmedLabel

        return ActionPlan(
            kind: .textFill,
            title: "Fill \(displayLabel)",
            targetAppName: targetAppName,
            risk: .medium,
            steps: [
                ActionPlanStep(
                    operation: .setFieldText,
                    label: displayLabel,
                    redactedValue: redacted(trimmedValue),
                    metadata: [
                        "characters": "\(trimmedValue.count)",
                        "source": source
                    ]
                )
            ]
        )
    }

    public static func formFillPlan(fieldCount: Int, targetAppName: String?) -> ActionPlan {
        ActionPlan(
            kind: .formFill,
            title: "Fill visible form fields",
            targetAppName: targetAppName,
            risk: .medium,
            steps: [
                ActionPlanStep(
                    operation: .setFieldText,
                    label: "Visible form fields",
                    redactedValue: "\(fieldCount) field\(fieldCount == 1 ? "" : "s")",
                    metadata: ["fields": "\(fieldCount)"]
                )
            ]
        )
    }

    public static func redacted(_ value: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.isEmpty == false else { return "" }
        guard trimmed.count > 4 else { return String(repeating: "•", count: trimmed.count) }

        let prefix = trimmed.prefix(2)
        let suffix = trimmed.suffix(2)
        return "\(prefix)\(String(repeating: "•", count: min(8, trimmed.count - 4)))\(suffix)"
    }
}
