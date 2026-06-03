import Foundation

public enum PluginApprovalPolicy {
    public static let formFillerPluginID = "form-filler"

    public static func isApproved(pluginID: String, approvedPluginIDs: Set<String>) -> Bool {
        approvedPluginIDs.contains(pluginID)
    }

    public static func formFillerIsApproved(approvedPluginIDs: Set<String>) -> Bool {
        isApproved(pluginID: formFillerPluginID, approvedPluginIDs: approvedPluginIDs)
    }
}
