import Foundation

public struct SessionHealthRecord: Codable, Equatable, Sendable {
    public enum State: String, Codable, Equatable, Sendable {
        case running
        case cleanExit
    }

    public let sessionID: UUID
    public let launchedAt: Date
    public var lastHeartbeatAt: Date
    public var endedAt: Date?
    public var state: State

    public init(
        sessionID: UUID = UUID(),
        launchedAt: Date = Date(),
        lastHeartbeatAt: Date = Date(),
        endedAt: Date? = nil,
        state: State = .running
    ) {
        self.sessionID = sessionID
        self.launchedAt = launchedAt
        self.lastHeartbeatAt = lastHeartbeatAt
        self.endedAt = endedAt
        self.state = state
    }

    public var exitedCleanly: Bool {
        state == .cleanExit && endedAt != nil
    }
}

public final class SessionHealthStore {
    private let fileURL: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(fileURL: URL = SessionHealthStore.defaultFileURL()) {
        self.fileURL = fileURL

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        self.encoder = encoder

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        self.decoder = decoder
    }

    public static func defaultFileURL() -> URL {
        let baseURL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")

        return baseURL
            .appendingPathComponent("Nwaboi", isDirectory: true)
            .appendingPathComponent("session-health.json")
    }

    @discardableResult
    public func beginSession(now: Date = Date(), sessionID: UUID = UUID()) throws -> SessionHealthRecord? {
        let previous = try load()
        try save(SessionHealthRecord(
            sessionID: sessionID,
            launchedAt: now,
            lastHeartbeatAt: now,
            state: .running
        ))
        return previous
    }

    public func heartbeat(now: Date = Date()) throws {
        var record = try load() ?? SessionHealthRecord(launchedAt: now, lastHeartbeatAt: now)
        record.lastHeartbeatAt = now
        try save(record)
    }

    public func endSession(now: Date = Date()) throws {
        var record = try load() ?? SessionHealthRecord(launchedAt: now, lastHeartbeatAt: now)
        record.lastHeartbeatAt = now
        record.endedAt = now
        record.state = .cleanExit
        try save(record)
    }

    public func load() throws -> SessionHealthRecord? {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return nil }

        let data = try Data(contentsOf: fileURL)
        return try decoder.decode(SessionHealthRecord.self, from: data)
    }

    public func removeAll() throws {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        try FileManager.default.removeItem(at: fileURL)
    }

    private func save(_ record: SessionHealthRecord) throws {
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )

        let data = try encoder.encode(record)
        try data.write(to: fileURL, options: .atomic)
    }
}
