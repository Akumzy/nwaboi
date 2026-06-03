import Foundation
import Testing
@testable import NwaboiCore

@Test func appStateStoreReturnsEmptyStateWhenFileIsMissing() throws {
    let fileURL = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString)
        .appendingPathComponent("state.json")
    let store = AppStateStore(fileURL: fileURL)

    let state = try store.load()

    #expect(state == PersistedAppState())
}

@Test func appStateStorePersistsCaptureMetadata() throws {
    let fileURL = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString)
        .appendingPathComponent("state.json")
    let store = AppStateStore(fileURL: fileURL)
    let capturedAt = Date(timeIntervalSince1970: 1_800_000)

    try store.save(PersistedAppState(
        captureCount: 3,
        lastCapturedAt: capturedAt,
        lastCaptureSize: "1440x900"
    ))

    let state = try store.load()

    #expect(state.captureCount == 3)
    #expect(state.lastCapturedAt == capturedAt)
    #expect(state.lastCaptureSize == "1440x900")
}

@Test func persistedAppStateNormalizesUnsafeValues() {
    let state = PersistedAppState(captureCount: -2, lastCapturedAt: nil, lastCaptureSize: "")

    #expect(state.captureCount == 0)
    #expect(state.lastCaptureSize == nil)
}
