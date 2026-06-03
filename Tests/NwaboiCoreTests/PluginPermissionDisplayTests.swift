import Testing
@testable import NwaboiCore

@Test func pluginPermissionDisplayNamesAreUserReadable() {
    #expect(PluginPermission.readAccessibilityTree.displayName == "Read accessibility tree")
    #expect(PluginPermission.setTextFields.displayName == "Set text fields")
    #expect(PluginPermission.network.reviewDescription.contains("after confirmation"))
}
