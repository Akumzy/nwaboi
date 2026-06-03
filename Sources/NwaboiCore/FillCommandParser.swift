import Foundation

public struct FillCommandValue: Equatable, Sendable {
    public let label: String
    public let value: String

    public init(label: String, value: String) {
        self.label = label.trimmingCharacters(in: .whitespacesAndNewlines)
        self.value = value.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

public enum FillCommand: Equatable, Sendable {
    case preset
    case focused(String)
    case targeted([FillCommandValue])
    case screenGrounded(String)
    case missingDetails
}

public enum FillCommandParser {
    public static func parse(_ text: String) -> FillCommand? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.isEmpty == false else { return nil }

        let lowercased = trimmed.lowercased()
        guard isFillLike(lowercased) else { return nil }

        if wantsPreset(lowercased) {
            return .preset
        }

        if let value = valueAfterPrefix(trimmed, prefix: "fill focused field with") {
            return value.isEmpty ? .missingDetails : .focused(value)
        }

        if let value = valueAfterPrefix(trimmed, prefix: "fill current field with") {
            return value.isEmpty ? .missingDetails : .focused(value)
        }

        if let value = valueAfterPrefix(trimmed, prefix: "fill this field with") {
            return value.isEmpty ? .missingDetails : .focused(value)
        }

        if lowercased.hasPrefix("update ")
            || lowercased.hasPrefix("replace ")
            || trimmed.contains(where: \.isNewline) {
            return .screenGrounded(trimmed)
        }

        if let value = valueAfterPrefix(trimmed, prefix: "type") {
            return value.isEmpty ? .missingDetails : .focused(value)
        }

        if let value = valueAfterPrefix(trimmed, prefix: "input") {
            return value.isEmpty ? .missingDetails : .focused(value)
        }

        let requests = targetedValues(from: trimmed)
        if requests.isEmpty == false {
            return .targeted(requests)
        }

        return .screenGrounded(trimmed)
    }

    private static func isFillLike(_ lowercased: String) -> Bool {
        lowercased.contains("fill")
            || lowercased.contains("copy")
            || lowercased.hasPrefix("type ")
            || lowercased.hasPrefix("input ")
            || lowercased.hasPrefix("set ")
            || lowercased.hasPrefix("put ")
            || lowercased.hasPrefix("update ")
            || lowercased.hasPrefix("replace ")
            || lowercased.hasPrefix("search ")
            || lowercased.hasPrefix("find ")
    }

    private static func wantsPreset(_ lowercased: String) -> Bool {
        guard lowercased.contains("fill") else { return false }

        return lowercased.contains("preset")
            || lowercased.contains("profile")
            || lowercased.contains("settings")
            || lowercased == "fill form"
            || lowercased == "fill this form"
            || lowercased == "preview fill"
            || lowercased == "preview form fill"
    }

    private static func targetedValues(from text: String) -> [FillCommandValue] {
        normalizedSegments(from: text).compactMap(targetedValue)
    }

    private static func normalizedSegments(from text: String) -> [String] {
        text
            .replacingOccurrences(of: ";", with: ",")
            .replacingOccurrences(of: " and ", with: ",", options: [.caseInsensitive])
            .split(separator: ",")
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.isEmpty == false }
    }

    private static func targetedValue(from segment: String) -> FillCommandValue? {
        let cleaned = stripLeadingCommandWords(from: segment)
        if let value = splitTargetedValue(cleaned, separators: [":", "="]) {
            return value
        }

        if let value = splitTargetedValue(cleaned, separators: [" with "]) {
            return value
        }

        return nil
    }

    private static func stripLeadingCommandWords(from segment: String) -> String {
        var result = segment.trimmingCharacters(in: .whitespacesAndNewlines)
        let prefixes = [
            "fill this form with",
            "fill form with",
            "fill",
            "set",
            "put",
            "input"
        ]

        for prefix in prefixes {
            if let value = valueAfterPrefix(result, prefix: prefix) {
                result = value
                break
            }
        }

        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func stripValueSeparator(from rawValue: String) -> String {
        var result = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        for prefix in ["with", "as", "to", ":", "="] {
            if let value = valueAfterPrefix(result, prefix: prefix) {
                result = value
                break
            }
        }

        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func splitTargetedValue(_ text: String, separators: [String]) -> FillCommandValue? {
        for separator in separators {
            guard let range = text.range(of: separator, options: [.caseInsensitive]) else {
                continue
            }

            let label = String(text[..<range.lowerBound])
                .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "`\"'")))
            let value = stripValueSeparator(from: String(text[range.upperBound...]))
            guard label.isEmpty == false, value.isEmpty == false else {
                return nil
            }

            return FillCommandValue(label: label, value: value)
        }

        return nil
    }

    private static func valueAfterPrefix(_ value: String, prefix: String) -> String? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.lowercased().hasPrefix(prefix.lowercased()) else {
            return nil
        }

        return String(trimmed.dropFirst(prefix.count))
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
