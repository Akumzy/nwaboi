import Foundation

public enum ComputerUseIntentDetector {
    private static let actionTerms = [
        "accept", "activate", "attach", "back", "bookmark", "cancel", "check",
        "choose", "clear", "click", "close", "compose", "copy", "create", "cut",
        "delete", "dismiss", "download", "drag", "drop", "enter", "fill", "find",
        "focus", "forward", "go to", "input", "launch", "log in", "log out",
        "maximize", "minimize", "move", "navigate", "new", "open", "paste", "press",
        "quit", "refresh", "reload", "remove", "replace", "reply", "resize", "run",
        "save", "scroll", "search", "select", "send", "set", "sign in", "sign out",
        "submit", "switch", "toggle", "turn off", "turn on", "type", "uncheck",
        "update", "upload", "zoom"
    ]

    private static let leadingActionPhrases = [
        "can you", "could you", "please", "i need you to", "i want you to",
        "help me", "make it", "do", "use the computer to"
    ]

    private static let readOnlyQuestionPrefixes = [
        "what", "who", "why", "how", "describe", "summarize", "read",
        "explain", "is", "are", "do you see"
    ]

    public static func shouldUseComputerUse(for text: String) -> Bool {
        let normalized = normalize(text)
        guard normalized.isEmpty == false else {
            return false
        }

        if isReadOnlyQuestion(normalized) {
            return containsActionTermAfterConnector(in: normalized)
        }

        if containsActionTerm(in: normalized) {
            return true
        }

        return leadingActionPhrases.contains { phrase in
            normalized == phrase || normalized.hasPrefix("\(phrase) ")
        }
    }

    private static func isReadOnlyQuestion(_ normalized: String) -> Bool {
        readOnlyQuestionPrefixes.contains { prefix in
            normalized == prefix || normalized.hasPrefix("\(prefix) ")
        }
    }

    private static func containsActionTermAfterConnector(in normalized: String) -> Bool {
        actionTerms.contains { term in
            normalized.contains(" and \(term)")
                || normalized.contains(" then \(term)")
                || normalized.contains(" if not \(term)")
                || normalized.contains(" if it is not \(term)")
                || normalized.contains(" if it isn't \(term)")
        }
    }

    private static func containsActionTerm(in normalized: String) -> Bool {
        actionTerms.contains { term in
            normalized == term
                || normalized.hasPrefix("\(term) ")
                || normalized.hasSuffix(" \(term)")
                || normalized.contains(" \(term) ")
        }
    }

    private static func normalize(_ text: String) -> String {
        let lowercased = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let separators = CharacterSet.alphanumerics.inverted
        return lowercased
            .components(separatedBy: separators)
            .filter { $0.isEmpty == false }
            .joined(separator: " ")
    }
}
