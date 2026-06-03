import Foundation

public struct DiagnosticsLogEntry: Codable, Identifiable, Equatable {
    public enum Level: String, Codable, Equatable, Sendable {
        case info
        case warning
        case error
    }

    public let id: UUID
    public let timestamp: Date
    public let level: Level
    public let subsystem: String
    public let event: String
    public let message: String
    public let metadata: [String: String]

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        level: Level,
        subsystem: String,
        event: String,
        message: String,
        metadata: [String: String] = [:]
    ) {
        self.id = id
        self.timestamp = timestamp
        self.level = level
        self.subsystem = subsystem
        self.event = event
        self.message = message
        self.metadata = DiagnosticsRedactor.redacted(metadata)
    }
}

public final class DiagnosticsLogStore {
    public struct RetentionPolicy: Equatable, Sendable {
        public let maxAgeDays: Int
        public let maxEntries: Int

        public init(maxAgeDays: Int = 14, maxEntries: Int = 2_000) {
            self.maxAgeDays = maxAgeDays
            self.maxEntries = maxEntries
        }

        public static let `default` = RetentionPolicy()
    }

    private let fileURL: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(fileURL: URL = DiagnosticsLogStore.defaultFileURL()) {
        self.fileURL = fileURL

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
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
            .appendingPathComponent("diagnostics-log.jsonl")
    }

    @discardableResult
    public func append(_ entry: DiagnosticsLogEntry) throws -> DiagnosticsLogEntry {
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )

        let data = try encoder.encode(entry)
        let line = data + Data([0x0A])

        if FileManager.default.fileExists(atPath: fileURL.path) {
            let handle = try FileHandle(forWritingTo: fileURL)
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: line)
        } else {
            try line.write(to: fileURL, options: .atomic)
        }

        return entry
    }

    public func loadAll() throws -> [DiagnosticsLogEntry] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return [] }

        let data = try Data(contentsOf: fileURL)
        guard let contents = String(data: data, encoding: .utf8) else { return [] }

        return contents
            .split(separator: "\n")
            .compactMap { line -> DiagnosticsLogEntry? in
                guard let data = line.data(using: .utf8) else { return nil }
                return try? decoder.decode(DiagnosticsLogEntry.self, from: data)
            }
    }

    public func prune(policy: RetentionPolicy = .default, now: Date = Date()) throws {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }

        let entries = try loadAll()
        let cutoff = Calendar(identifier: .gregorian).date(
            byAdding: .day,
            value: -max(0, policy.maxAgeDays),
            to: now
        ) ?? now

        let retained = entries
            .filter { $0.timestamp >= cutoff }
            .suffix(max(0, policy.maxEntries))

        try rewrite(Array(retained))
    }

    public func removeAll() throws {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        try FileManager.default.removeItem(at: fileURL)
    }

    private func rewrite(_ entries: [DiagnosticsLogEntry]) throws {
        guard entries.isEmpty == false else {
            try removeAll()
            return
        }

        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )

        let data = try entries.reduce(into: Data()) { partialResult, entry in
            partialResult.append(try encoder.encode(entry))
            partialResult.append(0x0A)
        }

        try data.write(to: fileURL, options: .atomic)
    }
}

public enum DiagnosticsRedactor {
    private static let sensitiveKeys = [
        "apiKey", "authorization", "token", "secret", "password", "prompt",
        "response", "screenshot", "image", "value", "email", "phone"
    ]

    public static func redacted(_ metadata: [String: String]) -> [String: String] {
        metadata.mapValues { value in
            value.count > 160 ? String(value.prefix(160)) + "..." : value
        }.mapValues { $0 }
            .reduce(into: [String: String]()) { result, pair in
                let key = pair.key
                if sensitiveKeys.contains(where: { key.lowercased().contains($0.lowercased()) }) {
                    result[key] = "[redacted]"
                } else {
                    result[key] = pair.value
                }
            }
    }
}
