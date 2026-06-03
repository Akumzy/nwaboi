import Foundation

struct AppConfiguration {
    let openAIAPIKey: String?
    let openAIModel: String
    let openAIComputerModel: String?

    init(openAIAPIKey: String?, openAIModel: String, openAIComputerModel: String? = nil) {
        self.openAIAPIKey = openAIAPIKey
        self.openAIModel = openAIModel
        self.openAIComputerModel = openAIComputerModel
    }

    static func load() -> AppConfiguration {
        let environment = ProcessInfo.processInfo.environment
        let fileConfig = loadFileConfig()
        let keychain = KeychainStore()

        return AppConfiguration(
            openAIAPIKey: nonEmpty(environment["OPENAI_API_KEY"])
                ?? (try? keychain.string(for: "openAIAPIKey")).flatMap(nonEmpty)
                ?? nonEmpty(fileConfig["openAIAPIKey"]),
            openAIModel: nonEmpty(environment["NWABOI_OPENAI_MODEL"])
                ?? nonEmpty(UserDefaults.standard.string(forKey: "openAIModel"))
                ?? nonEmpty(fileConfig["openAIModel"])
                ?? "gpt-4.1-mini",
            openAIComputerModel: nonEmpty(environment["NWABOI_OPENAI_COMPUTER_MODEL"])
                ?? nonEmpty(UserDefaults.standard.string(forKey: "openAIComputerModel"))
                ?? nonEmpty(fileConfig["openAIComputerModel"])
        )
    }

    private static func loadFileConfig() -> [String: String] {
        let url = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".nwaboi")
            .appendingPathComponent("config.json")

        guard let data = try? Data(contentsOf: url),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else {
            return [:]
        }

        return object.compactMapValues { $0 as? String }
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              value.isEmpty == false
        else {
            return nil
        }

        return value
    }
}
