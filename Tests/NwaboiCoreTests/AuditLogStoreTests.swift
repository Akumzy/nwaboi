import Foundation
import Testing
@testable import NwaboiCore

@Test func auditLogPersistsMostRecentEntriesFirst() throws {
    let fileURL = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString)
        .appendingPathComponent("audit-log.jsonl")
    let store = AuditLogStore(fileURL: fileURL)

    try store.append(AuditLogEntry(kind: .screenCapture, summary: "Captured screen", appName: "Safari", metadata: ["size": "1280x720"]))
    try store.append(AuditLogEntry(kind: .formApply, summary: "Applied 2 fields", appName: "Safari"))

    let recent = try store.loadRecent(limit: 2)

    #expect(recent.count == 2)
    #expect(recent[0].kind == .formApply)
    #expect(recent[1].metadata["size"] == "1280x720")
}

@Test func auditLogLimitIsRespected() throws {
    let fileURL = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString)
        .appendingPathComponent("audit-log.jsonl")
    let store = AuditLogStore(fileURL: fileURL)

    try store.append(AuditLogEntry(kind: .screenCapture, summary: "one"))
    try store.append(AuditLogEntry(kind: .screenCapture, summary: "two"))
    try store.append(AuditLogEntry(kind: .screenCapture, summary: "three"))

    let recent = try store.loadRecent(limit: 2)

    #expect(recent.map(\.summary) == ["three", "two"])
}

@Test func auditLogPruneRemovesOldEntriesAndRespectsMaxCount() throws {
    let fileURL = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString)
        .appendingPathComponent("audit-log.jsonl")
    let store = AuditLogStore(fileURL: fileURL)
    let now = Date(timeIntervalSince1970: 1_000_000)

    try store.append(AuditLogEntry(timestamp: now.addingTimeInterval(-60 * 60 * 24 * 40), kind: .screenCapture, summary: "old"))
    try store.append(AuditLogEntry(timestamp: now.addingTimeInterval(-60 * 60 * 24 * 2), kind: .screenCapture, summary: "recent one"))
    try store.append(AuditLogEntry(timestamp: now.addingTimeInterval(-60), kind: .screenCapture, summary: "recent two"))

    try store.prune(policy: AuditLogStore.RetentionPolicy(maxAgeDays: 30, maxEntries: 1), now: now)

    let all = try store.loadAll()

    #expect(all.map(\.summary) == ["recent two"])
}
