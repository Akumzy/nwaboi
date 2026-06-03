import Foundation

public struct PersistedAppState: Codable, Equatable, Sendable {
    public var captureCount: Int
    public var lastCapturedAt: Date?
    public var lastCaptureSize: String?

    public init(
        captureCount: Int = 0,
        lastCapturedAt: Date? = nil,
        lastCaptureSize: String? = nil
    ) {
        self.captureCount = max(0, captureCount)
        self.lastCapturedAt = lastCapturedAt
        self.lastCaptureSize = lastCaptureSize?.isEmpty == false ? lastCaptureSize : nil
    }
}

public final class AppStateStore {
    private let fileURL: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(fileURL: URL = AppStateStore.defaultFileURL()) {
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
            .appendingPathComponent("state.json")
    }

    public func load() throws -> PersistedAppState {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return PersistedAppState()
        }

        let data = try Data(contentsOf: fileURL)
        return try decoder.decode(PersistedAppState.self, from: data)
    }

    public func save(_ state: PersistedAppState) throws {
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )

        let data = try encoder.encode(state)
        try data.write(to: fileURL, options: .atomic)
    }

    public func removeAll() throws {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        try FileManager.default.removeItem(at: fileURL)
    }
}
