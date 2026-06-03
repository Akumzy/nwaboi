import Testing
@testable import NwaboiCore

@Test func textFillPlanRequiresConfirmationAndRedactsValue() {
    let plan = ActionPlanFactory.textFillPlan(value: "SensitiveValue", targetAppName: "Safari")

    #expect(plan?.requiresConfirmation == true)
    #expect(plan?.executable == true)
    #expect(plan?.steps.first?.operation == .setFocusedText)
    #expect(plan?.steps.first?.redactedValue != "SensitiveValue")
}

@Test func emptyTextFillPlanIsRejected() {
    let plan = ActionPlanFactory.textFillPlan(value: "   ", targetAppName: "Safari")

    #expect(plan == nil)
}

@Test func fieldFillPlanUsesVisibleFieldLabelAndSource() {
    let plan = ActionPlanFactory.fieldFillPlan(value: "hello", fieldLabel: "Customer search", targetAppName: "Google Chrome", source: "prompt value")

    #expect(plan?.title == "Fill Customer search")
    #expect(plan?.steps.first?.operation == .setFieldText)
    #expect(plan?.steps.first?.label == "Customer search")
    #expect(plan?.steps.first?.metadata["source"] == "prompt value")
}
