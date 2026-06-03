import Foundation

public enum VisibleValueExtractor {
    public static func firstEmail(in text: String) -> String? {
        emails(in: text).first
    }

    public static func email(in text: String, ordinal: Int) -> String? {
        guard ordinal > 0 else { return nil }
        let values = emails(in: text)
        guard values.indices.contains(ordinal - 1) else { return nil }
        return values[ordinal - 1]
    }

    public static func emails(in text: String) -> [String] {
        let pattern = #"[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}"#
        return matches(in: text, pattern: pattern, options: [.caseInsensitive])
    }

    public static func firstPhoneNumber(in text: String) -> String? {
        phoneNumbers(in: text).first
    }

    public static func phoneNumbers(in text: String) -> [String] {
        let pattern = #"(?<![A-Z0-9])\+?\d[\d\s().-]{6,}\d(?![A-Z0-9])"#
        return matches(in: text, pattern: pattern, options: [.caseInsensitive])
    }

    public static func firstURL(in text: String) -> String? {
        urls(in: text).first
    }

    public static func urls(in text: String) -> [String] {
        let pattern = #"(https?://[^\s<>()]+|www\.[^\s<>()]+)"#
        return matches(in: text, pattern: pattern, options: [.caseInsensitive])
    }

    private static func matches(in text: String, pattern: String, options: NSRegularExpression.Options) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else { return [] }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        var values: [String] = []
        var lastValue: String?

        regex.enumerateMatches(in: text, range: range) { match, _, _ in
            guard let match,
                  let matchRange = Range(match.range, in: text)
            else {
                return
            }

            let value = String(text[matchRange]).trimmingCharacters(in: CharacterSet(charactersIn: ".,;:)>]"))
            guard value.isEmpty == false else { return }
            if value != lastValue {
                values.append(value)
                lastValue = value
            }
        }

        return values
    }
}
