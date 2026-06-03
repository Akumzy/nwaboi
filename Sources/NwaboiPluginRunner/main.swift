import Foundation
import NwaboiCore

let input = FileHandle.standardInput.readDataToEndOfFile()
let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted, .sortedKeys]

func write(_ decision: PluginExecutionDecision) {
    if let data = try? encoder.encode(decision) {
        FileHandle.standardOutput.write(data)
        FileHandle.standardOutput.write(Data([0x0A]))
    }
}

do {
    let decoder = JSONDecoder()
    var request = try decoder.decode(PluginExecutionRequest.self, from: input)

    let environmentEnabled = ProcessInfo.processInfo.environment["NWABOI_ENABLE_PLUGIN_EXECUTION"] == "true"
    if environmentEnabled != request.externalExecutionEnabled {
        request = PluginExecutionRequest(
            manifest: request.manifest,
            toolName: request.toolName,
            input: request.input,
            pluginApproved: request.pluginApproved,
            confirmationGranted: request.confirmationGranted,
            externalExecutionEnabled: environmentEnabled
        )
    }

    write(PluginExecutionPolicy.decide(request))
} catch {
    write(PluginExecutionDecision(
        status: .denied,
        reason: "Plugin runner request could not be decoded: \(error.localizedDescription)",
        pluginID: "unknown",
        toolName: "unknown",
        requiresConfirmation: false,
        sensitivePermissions: []
    ))
    exit(1)
}
