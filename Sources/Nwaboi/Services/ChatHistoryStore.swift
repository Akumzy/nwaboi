import Foundation

final class ChatHistoryStore {
    struct RetentionPolicy {
        let maxSessions: Int
        let maxMessagesPerSession: Int

        static let `default` = RetentionPolicy(maxSessions: 50, maxMessagesPerSession: 300)
    }

    private let fileURL: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder
    private let retentionPolicy: RetentionPolicy

    init(
        fileURL: URL = ChatHistoryStore.defaultFileURL(),
        retentionPolicy: RetentionPolicy = .default
    ) {
        self.fileURL = fileURL
        self.retentionPolicy = retentionPolicy

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        self.encoder = encoder

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        self.decoder = decoder
    }

    static func defaultFileURL() -> URL {
        let baseURL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")

        return baseURL
            .appendingPathComponent("Nwaboi", isDirectory: true)
            .appendingPathComponent("chat-history.json")
    }

    func load() throws -> [ChatSession] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return []
        }

        let data = try Data(contentsOf: fileURL)
        return try decoder.decode([ChatSession].self, from: data)
            .sorted { $0.updatedAt > $1.updatedAt }
    }

    func save(_ sessions: [ChatSession]) throws {
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )

        let retained = sessions
            .sorted { $0.updatedAt > $1.updatedAt }
            .prefix(max(0, retentionPolicy.maxSessions))
            .map { session in
                var session = session
                if session.messages.count > retentionPolicy.maxMessagesPerSession {
                    session.messages = Array(session.messages.suffix(retentionPolicy.maxMessagesPerSession))
                }
                return session
            }

        let data = try encoder.encode(Array(retained))
        try data.write(to: fileURL, options: .atomic)
    }

    func removeAll() throws {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        try FileManager.default.removeItem(at: fileURL)
    }
}
