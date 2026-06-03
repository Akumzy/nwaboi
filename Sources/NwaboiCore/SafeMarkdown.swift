import Foundation

public enum SafeMarkdown {
    public static func attributedString(from markdown: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(
            interpretedSyntax: .inlineOnlyPreservingWhitespace,
            failurePolicy: .returnPartiallyParsedIfPossible
        )

        var attributed = (try? AttributedString(markdown: markdown, options: options)) ?? AttributedString(markdown)

        for run in attributed.runs where run.link != nil {
            attributed[run.range].link = nil
        }

        return attributed
    }
}
