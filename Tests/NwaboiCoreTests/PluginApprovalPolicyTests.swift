import Testing
@testable import NwaboiCore

@Test func formFillerApprovalPolicyRequiresExplicitApproval() {
    #expect(PluginApprovalPolicy.formFillerIsApproved(approvedPluginIDs: []) == false)
    #expect(PluginApprovalPolicy.formFillerIsApproved(approvedPluginIDs: ["form-filler"]) == true)
    #expect(PluginApprovalPolicy.formFillerIsApproved(approvedPluginIDs: ["other-plugin"]) == false)
}
