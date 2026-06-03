import Foundation

final class UserProfileStore {
    private let fileURL: URL
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(fileURL: URL = UserProfileStore.defaultFileURL()) {
        self.fileURL = fileURL
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    }

    static func defaultFileURL() -> URL {
        let baseURL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")

        return baseURL
            .appendingPathComponent("Nwaboi", isDirectory: true)
            .appendingPathComponent("profile.json")
    }

    func load() -> UserProfileSettings {
        guard let data = try? Data(contentsOf: fileURL),
              let profile = try? decoder.decode(UserProfileSettings.self, from: data)
        else {
            return UserProfileSettings()
        }

        return profile
    }

    func save(_ profile: UserProfileSettings) throws {
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )

        let data = try encoder.encode(profile)
        try data.write(to: fileURL, options: .atomic)
    }

    func removeAll() throws {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        try FileManager.default.removeItem(at: fileURL)
    }
}
