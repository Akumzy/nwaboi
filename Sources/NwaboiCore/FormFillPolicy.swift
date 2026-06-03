import Foundation

public struct FormProfileField: Equatable, Sendable {
    public let keys: [String]
    public let value: String

    public init(keys: [String], value: String) {
        self.keys = keys
        self.value = value
    }
}

public enum FormFillPolicy {
    private static let sensitiveTerms = [
        "password", "passcode", "pin", "otp", "2fa", "mfa", "security code",
        "cvv", "cvc", "card", "credit", "debit", "bank", "ssn", "social security",
        "government id", "national id", "passport", "driver license", "driver's license"
    ]

    private static let genericLabels = [
        "text field",
        "text area",
        "combo box",
        "edit text",
        "search text field"
    ]

    public static func firstUsableLabel(from candidates: [String?]) -> String? {
        candidates
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { $0.isEmpty == false && isGenericLabel($0) == false }
    }

    public static func isGenericLabel(_ label: String) -> Bool {
        genericLabels.contains(normalized(label))
    }

    public static func isSensitiveLabel(_ label: String) -> Bool {
        let normalizedLabel = normalized(label)
        return sensitiveTerms.contains { normalizedLabel.contains($0) }
    }

    public static func isNavigationLocationLabel(_ label: String) -> Bool {
        let normalizedLabel = normalized(label)
        let navigationTerms = [
            "omnibox",
            "address bar",
            "location bar",
            "url bar",
            "web address",
            "search google or type a url",
            "search or enter address",
            "search or type web address",
            "search or type url",
            "search or type a url"
        ]

        if navigationTerms.contains(where: { normalizedLabel.contains($0) }) {
            return true
        }

        return normalizedLabel.hasPrefix("http://")
            || normalizedLabel.hasPrefix("https://")
            || normalizedLabel.hasPrefix("localhost:")
    }

    public static func isNavigationLocationTarget(_ label: String) -> Bool {
        let normalizedLabel = normalized(label)
        let targetTerms = [
            "address bar",
            "location bar",
            "url bar",
            "browser address",
            "web address",
            "omnibox"
        ]

        return normalizedLabel == "url"
            || normalizedLabel == "link"
            || targetTerms.contains(where: { normalizedLabel.contains($0) })
    }

    public static func value(forLabel label: String, fields: [FormProfileField]) -> String? {
        guard isSensitiveLabel(label) == false else { return nil }

        let normalizedLabel = normalized(label)
        return fields.first { field in
            field.keys.contains { key in
                normalizedLabel.contains(normalized(key))
            }
        }?.value
    }

    public static func labelsMatch(_ label: String, requestedLabel: String) -> Bool {
        guard isSensitiveLabel(label) == false,
              isSensitiveLabel(requestedLabel) == false
        else {
            return false
        }

        let normalizedLabel = normalized(label)
        let normalizedRequest = normalized(requestedLabel)
        let compactLabel = normalizedLabel.replacingOccurrences(of: " ", with: "")
        let compactRequest = normalizedRequest.replacingOccurrences(of: " ", with: "")

        guard normalizedLabel.isEmpty == false,
              normalizedRequest.isEmpty == false,
              isGenericLabel(normalizedLabel) == false
        else {
            return false
        }

        if labelsAreSynonymous(normalizedLabel, normalizedRequest) {
            return true
        }

        return normalizedLabel.contains(normalizedRequest)
            || normalizedRequest.contains(normalizedLabel)
            || compactLabel.contains(compactRequest)
            || compactRequest.contains(compactLabel)
    }

    private static func labelsAreSynonymous(_ label: String, _ requestedLabel: String) -> Bool {
        let groups = [
            ["first name", "firstname", "given name"],
            ["middle name", "middlename", "other names"],
            ["last name", "lastname", "surname", "family name"]
        ]

        return groups.contains { group in
            group.contains(label) && group.contains(requestedLabel)
        }
    }

    private static func normalized(_ value: String) -> String {
        value
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "-", with: " ")
    }
}
