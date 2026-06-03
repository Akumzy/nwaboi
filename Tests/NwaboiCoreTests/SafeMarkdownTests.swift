import Foundation
import Testing
@testable import NwaboiCore

@Test func safeMarkdownAppliesInlineFormattingAndPreservesWhitespace() throws {
    let attributed = SafeMarkdown.attributedString(from: "**Bold**\n- item")

    #expect(String(attributed.characters) == "Bold\n- item")
    #expect(attributed.runs.contains { $0.inlinePresentationIntent?.contains(.stronglyEmphasized) == true })
}

@Test func safeMarkdownStripsLinkAttributes() throws {
    let attributed = SafeMarkdown.attributedString(from: "[Open](javascript:alert(1))")

    #expect(String(attributed.characters) == "Open")
    #expect(attributed.runs.contains { $0.link != nil } == false)
}

@Test func safeMarkdownLeavesHTMLAsText() throws {
    let attributed = SafeMarkdown.attributedString(from: "<script>alert(1)</script> **ok**")

    #expect(String(attributed.characters) == "<script>alert(1)</script> ok")
}
