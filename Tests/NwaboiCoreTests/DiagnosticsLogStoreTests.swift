import Foundation
import Testing
@testable import NwaboiCore

@Test func diagnosticsRedactsSensitiveMetadata() throws {
    let entry = DiagnosticsLogEntry(
        level: .info,
        subsystem: "ai",
        event: "request",
        message: "request started",
        metadata: ["apiKey": "secret", "model": "gpt-4.1-mini"]
    )

    #expect(entry.metadata["apiKey"] == "[redacted]")
    #expect(entry.metadata["model"] == "gpt-4.1-mini")
}

@Test func diagnosticsPruneRemovesOldEntriesAndRespectsMaxCount() throws {
    let fileURL = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString)
        .appendingPathComponent("diagnostics-log.jsonl")
    let store = DiagnosticsLogStore(fileURL: fileURL)
    let now = Date(timeIntervalSince1970: 1_000_000)

    try store.append(DiagnosticsLogEntry(timestamp: now.addingTimeInterval(-60 * 60 * 24 * 20), level: .info, subsystem: "app", event: "old", message: "old"))
    try store.append(DiagnosticsLogEntry(timestamp: now.addingTimeInterval(-60 * 60), level: .info, subsystem: "app", event: "new one", message: "new one"))
    try store.append(DiagnosticsLogEntry(timestamp: now.addingTimeInterval(-30), level: .info, subsystem: "app", event: "new two", message: "new two"))

    try store.prune(policy: DiagnosticsLogStore.RetentionPolicy(maxAgeDays: 14, maxEntries: 1), now: now)

    let entries = try store.loadAll()

    #expect(entries.map(\.event) == ["new two"])
}
