import Foundation

public struct AuditLogEntry: Codable, Identifiable, Equatable {
    public enum Kind: String, Codable, Equatable {
        case screenCapture
        case aiRequest
        case aiConnectionTest
        case formPreview
        case formApply
        case textFill
        case actionPlanCreated
        case actionPlanCancelled
        case pluginApproval
        case permissionRequest
        case settingsUpdate
        case error
    }

    public let id: UUID
    public let timestamp: Date
    public let kind: Kind
    public let summary: String
    public let appName: String?
    public let provider: String?
    public let metadata: [String: String]

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        kind: Kind,
        summary: String,
        appName: String? = nil,
        provider: String? = nil,
        metadata: [String: String] = [:]
    ) {
        self.id = id
        self.timestamp = timestamp
        self.kind = kind
        self.summary = summary
        self.appName = appName
        self.provider = provider
        self.metadata = metadata
    }
}

public final class AuditLogStore {
    public struct RetentionPolicy: Equatable, Sendable {
        public let maxAgeDays: Int
        public let maxEntries: Int

        public init(maxAgeDays: Int = 30, maxEntries: Int = 1_000) {
            self.maxAgeDays = maxAgeDays
            self.maxEntries = maxEntries
        }

        public static let `default` = RetentionPolicy()
    }

    private let fileURL: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(fileURL: URL = AuditLogStore.defaultFileURL()) {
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
            .appendingPathComponent("audit-log.jsonl")
    }

    @discardableResult
    public func append(_ entry: AuditLogEntry) throws -> AuditLogEntry {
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

    public func loadRecent(limit: Int = 25) throws -> [AuditLogEntry] {
        guard limit > 0 else { return [] }
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return [] }

        let data = try Data(contentsOf: fileURL)
        guard let contents = String(data: data, encoding: .utf8) else { return [] }

        let entries = contents
            .split(separator: "\n")
            .suffix(limit)
            .compactMap { line -> AuditLogEntry? in
                guard let data = line.data(using: .utf8) else { return nil }
                return try? decoder.decode(AuditLogEntry.self, from: data)
            }

        return entries.reversed()
    }

    public func loadAll() throws -> [AuditLogEntry] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return [] }

        let data = try Data(contentsOf: fileURL)
        guard let contents = String(data: data, encoding: .utf8) else { return [] }

        return contents
            .split(separator: "\n")
            .compactMap { line -> AuditLogEntry? in
                guard let data = line.data(using: .utf8) else { return nil }
                return try? decoder.decode(AuditLogEntry.self, from: data)
            }
    }

    public func removeAll() throws {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        try FileManager.default.removeItem(at: fileURL)
    }

    private func rewrite(_ entries: [AuditLogEntry]) throws {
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

public extension AuditLogEntry.Kind {
    var displayName: String {
        switch self {
        case .screenCapture:
            return "Screen"
        case .aiRequest:
            return "AI"
        case .aiConnectionTest:
            return "AI Test"
        case .formPreview:
            return "Preview"
        case .formApply:
            return "Apply"
        case .textFill:
            return "Fill"
        case .actionPlanCreated:
            return "Plan"
        case .actionPlanCancelled:
            return "Cancel"
        case .pluginApproval:
            return "Plugin"
        case .permissionRequest:
            return "Permission"
        case .settingsUpdate:
            return "Settings"
        case .error:
            return "Error"
        }
    }
}
