import Testing
@testable import NwaboiCore

@Test func fillCommandParsesPresetRequests() {
    #expect(FillCommandParser.parse("fill this form with my preset") == .preset)
    #expect(FillCommandParser.parse("preview form fill") == .preset)
}

@Test func fillCommandParsesFocusedFillRequests() {
    #expect(FillCommandParser.parse("fill focused field with hello") == .focused("hello"))
    #expect(FillCommandParser.parse("fill current field with hello") == .focused("hello"))
    #expect(FillCommandParser.parse("fill this field with hello") == .focused("hello"))
    #expect(FillCommandParser.parse("type hello") == .focused("hello"))
}

@Test func fillCommandDoesNotDefaultToFocusedFieldForGeneralFill() {
    #expect(FillCommandParser.parse("fill hello") == .screenGrounded("fill hello"))
    #expect(FillCommandParser.parse("fill hello on search") == .screenGrounded("fill hello on search"))
    #expect(FillCommandParser.parse("pick a value from the screen and use the value to fill on one field") == .screenGrounded("pick a value from the screen and use the value to fill on one field"))
}

@Test func fillCommandParsesTargetedFieldValues() {
    #expect(FillCommandParser.parse("fill email with akuma@example.com") == .targeted([
        FillCommandValue(label: "email", value: "akuma@example.com")
    ]))

    #expect(FillCommandParser.parse("fill display name with Akuma, support phone: 555-0100") == .targeted([
        FillCommandValue(label: "display name", value: "Akuma"),
        FillCommandValue(label: "support phone", value: "555-0100")
    ]))
}

@Test func fillCommandKeepsVisibleValueRequestsScreenGrounded() {
    #expect(FillCommandParser.parse("Yes I want you to fill the first email on the table to the search box there") == .screenGrounded("Yes I want you to fill the first email on the table to the search box there"))
    #expect(FillCommandParser.parse("put the first e-mail address in search") == .screenGrounded("put the first e-mail address in search"))
    #expect(FillCommandParser.parse("fill any email on the search") == .screenGrounded("fill any email on the search"))
}

@Test func fillCommandDoesNotSpecialCaseSearchRequests() {
    #expect(FillCommandParser.parse("search for the 11 email on the list") == .screenGrounded("search for the 11 email on the list"))
    #expect(FillCommandParser.parse("search for the 11th email on the list") == .screenGrounded("search for the 11th email on the list"))
    #expect(FillCommandParser.parse("search for the eleventh e-mail on the list") == .screenGrounded("search for the eleventh e-mail on the list"))
}

@Test func fillCommandKeepsUpdateAndMultilineRequestsScreenGrounded() {
    #expect(FillCommandParser.parse("update customer code: 123") == .screenGrounded("update customer code: 123"))
    #expect(FillCommandParser.parse("replace customer code with 123") == .screenGrounded("replace customer code with 123"))
    #expect(FillCommandParser.parse("fill these\ncustomer code: 123") == .screenGrounded("fill these\ncustomer code: 123"))
}

@Test func fillCommandKeepsRememberedValueRequestsScreenGrounded() {
    #expect(FillCommandParser.parse("copy any email on the table") == .screenGrounded("copy any email on the table"))
    #expect(FillCommandParser.parse("now fill it on the search") == .screenGrounded("now fill it on the search"))
    #expect(FillCommandParser.parse("put copied email in search") == .screenGrounded("put copied email in search"))
}

@Test func fillCommandReportsMissingTargetedValue() {
    #expect(FillCommandParser.parse("fill email") == .screenGrounded("fill email"))
}

@Test func fillCommandIgnoresNonFillRequests() {
    #expect(FillCommandParser.parse("what is on screen?") == nil)
}
