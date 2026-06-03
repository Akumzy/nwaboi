import Testing
@testable import NwaboiCore

@Test func firstUsableLabelSkipsGenericLabels() {
    let label = FormFillPolicy.firstUsableLabel(from: ["Text Field", " Email "])

    #expect(label == "Email")
}

@Test func sensitiveLabelsAreSkippedEvenWhenProfileMatches() {
    let value = FormFillPolicy.value(
        forLabel: "Credit card number",
        fields: [FormProfileField(keys: ["card"], value: "4111111111111111")]
    )

    #expect(value == nil)
}

@Test func profileValueMatchesNormalizedLabel() {
    let value = FormFillPolicy.value(
        forLabel: "E-mail address",
        fields: [FormProfileField(keys: ["email", "e-mail"], value: "akuma@example.com")]
    )

    #expect(value == "akuma@example.com")
}

@Test func requestedLabelMatchesEquivalentFieldLabel() {
    #expect(FormFillPolicy.labelsMatch("E-mail address", requestedLabel: "email"))
    #expect(FormFillPolicy.labelsMatch("Full Name", requestedLabel: "name"))
    #expect(FormFillPolicy.labelsMatch("Credit card number", requestedLabel: "card") == false)
}

@Test func requestedNameLabelsMatchCommonSynonyms() {
    #expect(FormFillPolicy.labelsMatch("Last Name", requestedLabel: "surname"))
    #expect(FormFillPolicy.labelsMatch("Family Name", requestedLabel: "surname"))
    #expect(FormFillPolicy.labelsMatch("Given Name", requestedLabel: "first name"))
}

@Test func browserLocationControlsAreNotNormalSearchTargets() {
    #expect(FormFillPolicy.isNavigationLocationLabel("Search Google or type a URL"))
    #expect(FormFillPolicy.isNavigationLocationTarget("search") == false)
    #expect(FormFillPolicy.isNavigationLocationTarget("address bar"))
    #expect(FormFillPolicy.isNavigationLocationTarget("url"))
}
