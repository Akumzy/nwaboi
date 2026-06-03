import Foundation

public final class TrustedPluginPublisherStore {
    private struct PublisherFile: Codable, Equatable {
        var publishers: [TrustedPluginPublisher]
    }

    private let fileURL: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(fileURL: URL = TrustedPluginPublisherStore.defaultFileURL()) {
        self.fileURL = fileURL

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        self.encoder = encoder

        self.decoder = JSONDecoder()
    }

    public static func defaultFileURL() -> URL {
        let baseURL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")

        return baseURL
            .appendingPathComponent("Nwaboi", isDirectory: true)
            .appendingPathComponent("trusted-plugin-publishers.json")
    }

    public func loadPublishers() throws -> [TrustedPluginPublisher] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return [] }

        let data = try Data(contentsOf: fileURL)
        let publisherFile = try decoder.decode(PublisherFile.self, from: data)
        return publisherFile.publishers.filter { publisher in
            publisher.keyID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
                && publisher.publicKeyBase64.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
        }
    }

    public func savePublishers(_ publishers: [TrustedPluginPublisher]) throws {
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )

        let ordered = publishers.sorted { $0.keyID < $1.keyID }
        let data = try encoder.encode(PublisherFile(publishers: ordered))
        try data.write(to: fileURL, options: .atomic)
    }

    public func removeAll() throws {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        try FileManager.default.removeItem(at: fileURL)
    }
}
