import Testing
@testable import NwaboiCore

@Test func firstEmailExtractsFirstVisibleEmail() {
    let text = "Name One one@example.com\nName Two two@example.com"

    #expect(VisibleValueExtractor.firstEmail(in: text) == "one@example.com")
}

@Test func emailExtractsNthVisibleEmail() {
    let text = (1...12)
        .map { "Row \($0) user\($0)@example.com" }
        .joined(separator: "\n")

    #expect(VisibleValueExtractor.email(in: text, ordinal: 11) == "user11@example.com")
    #expect(VisibleValueExtractor.email(in: text, ordinal: 13) == nil)
}

@Test func firstEmailTrimsTrailingPunctuation() {
    #expect(VisibleValueExtractor.firstEmail(in: "Contact akuma@example.com.") == "akuma@example.com")
}

@Test func firstEmailReturnsNilWhenAbsent() {
    #expect(VisibleValueExtractor.firstEmail(in: "No address here") == nil)
}

@Test func firstPhoneNumberExtractsVisiblePhone() {
    #expect(VisibleValueExtractor.firstPhoneNumber(in: "Call +1 (555) 010-2200 or 555-0103") == "+1 (555) 010-2200")
}

@Test func firstURLExtractsVisibleURL() {
    #expect(VisibleValueExtractor.firstURL(in: "Open https://example.com/path.") == "https://example.com/path")
}
