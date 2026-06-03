import CryptoKit
import Foundation

public struct PluginApproval: Codable, Equatable, Sendable {
    public let pluginID: String
    public let pluginVersion: String
    public let manifestFingerprint: String
    public let approvedAt: Date
    public let permissions: [PluginPermission]

    public init(
        pluginID: String,
        pluginVersion: String,
        manifestFingerprint: String,
        approvedAt: Date = Date(),
        permissions: [PluginPermission]
    ) {
        self.pluginID = pluginID
        self.pluginVersion = pluginVersion
        self.manifestFingerprint = manifestFingerprint
        self.approvedAt = approvedAt
        self.permissions = permissions
    }

    public func matches(_ manifest: PluginManifest) -> Bool {
        pluginID == manifest.id
            && pluginVersion == manifest.version
            && manifestFingerprint == manifest.fingerprint
            && Set(permissions) == Set(manifest.permissions)
    }
}

public extension PluginManifest {
    var fingerprint: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = (try? encoder.encode(self)) ?? Data()
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    var shortFingerprint: String {
        String(fingerprint.prefix(12))
    }
}

public final class PluginApprovalStore {
    private struct ApprovalFile: Codable, Equatable {
        var approvals: [PluginApproval]
    }

    private let fileURL: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(fileURL: URL = PluginApprovalStore.defaultFileURL()) {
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
            .appendingPathComponent("plugin-approvals.json")
    }

    public func loadApprovals() throws -> [PluginApproval] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return [] }

        let data = try Data(contentsOf: fileURL)
        return (try? decoder.decode(ApprovalFile.self, from: data).approvals) ?? []
    }

    public func approvedPluginIDs(for manifests: [PluginManifest]) throws -> Set<String> {
        let approvals = try loadApprovals()
        return Set(manifests.compactMap { manifest in
            approvals.contains(where: { $0.matches(manifest) }) ? manifest.id : nil
        })
    }

    public func approve(_ manifest: PluginManifest, now: Date = Date()) throws {
        var approvals = try loadApprovals()
        approvals.removeAll { $0.pluginID == manifest.id }
        approvals.append(PluginApproval(
            pluginID: manifest.id,
            pluginVersion: manifest.version,
            manifestFingerprint: manifest.fingerprint,
            approvedAt: now,
            permissions: manifest.permissions
        ))
        try save(approvals)
    }

    public func revoke(pluginID: String) throws {
        var approvals = try loadApprovals()
        approvals.removeAll { $0.pluginID == pluginID }
        try save(approvals)
    }

    public func prune(to manifests: [PluginManifest]) throws {
        let validIDs = Set(manifests.map(\.id))
        let approvals = try loadApprovals().filter { validIDs.contains($0.pluginID) }
        try save(approvals)
    }

    public func removeAll() throws {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        try FileManager.default.removeItem(at: fileURL)
    }

    private func save(_ approvals: [PluginApproval]) throws {
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )

        let ordered = approvals.sorted { $0.pluginID < $1.pluginID }
        let data = try encoder.encode(ApprovalFile(approvals: ordered))
        try data.write(to: fileURL, options: .atomic)
    }
}
