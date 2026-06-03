import Foundation
import Testing
@testable import NwaboiCore

@Test func sessionHealthBeginsRunningSessionWhenNoPreviousRecordExists() throws {
    let fileURL = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString)
        .appendingPathComponent("session-health.json")
    let store = SessionHealthStore(fileURL: fileURL)
    let now = Date(timeIntervalSince1970: 1_900_000)
    let sessionID = UUID()

    let previous = try store.beginSession(now: now, sessionID: sessionID)
    let loadedCurrent = try store.load()
    let current = try #require(loadedCurrent)

    #expect(previous == nil)
    #expect(current.sessionID == sessionID)
    #expect(current.launchedAt == now)
    #expect(current.lastHeartbeatAt == now)
    #expect(current.state == .running)
    #expect(current.exitedCleanly == false)
}

@Test func sessionHealthReportsCleanPreviousSession() throws {
    let fileURL = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString)
        .appendingPathComponent("session-health.json")
    let store = SessionHealthStore(fileURL: fileURL)
    let firstLaunch = Date(timeIntervalSince1970: 1_900_000)
    let cleanExit = firstLaunch.addingTimeInterval(60)
    let secondLaunch = cleanExit.addingTimeInterval(30)

    try store.beginSession(now: firstLaunch, sessionID: UUID())
    try store.endSession(now: cleanExit)
    let loadedPrevious = try store.beginSession(now: secondLaunch, sessionID: UUID())
    let previous = try #require(loadedPrevious)

    #expect(previous.exitedCleanly == true)
    #expect(previous.endedAt == cleanExit)
}

@Test func sessionHealthReportsInterruptedPreviousSession() throws {
    let fileURL = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString)
        .appendingPathComponent("session-health.json")
    let store = SessionHealthStore(fileURL: fileURL)
    let firstLaunch = Date(timeIntervalSince1970: 1_900_000)
    let heartbeat = firstLaunch.addingTimeInterval(45)
    let secondLaunch = heartbeat.addingTimeInterval(30)

    try store.beginSession(now: firstLaunch, sessionID: UUID())
    try store.heartbeat(now: heartbeat)
    let loadedPrevious = try store.beginSession(now: secondLaunch, sessionID: UUID())
    let previous = try #require(loadedPrevious)

    #expect(previous.exitedCleanly == false)
    #expect(previous.lastHeartbeatAt == heartbeat)
    #expect(previous.endedAt == nil)
}
