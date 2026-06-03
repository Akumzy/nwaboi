import Foundation
import NwaboiCore

struct PluginLoadReport {
    var loaded: [PluginManifest]
    var rejected: [RejectedPluginManifest]
}

struct RejectedPluginManifest: Identifiable, Equatable {
    var id: String { manifestPath }

    let manifestPath: String
    let reason: String
}

final class PluginRegistry {
    func loadBundledManifests() -> [PluginManifest] {
        loadBundledReport().loaded
    }

    func loadBundledReport() -> PluginLoadReport {
        let candidates = [
            Bundle.main.resourceURL?.appendingPathComponent("Plugins"),
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Plugins")
        ].compactMap { $0 }

        for directory in candidates {
            let report = loadReport(from: directory)
            if report.loaded.isEmpty == false || report.rejected.isEmpty == false {
                return report
            }
        }

        return PluginLoadReport(loaded: [], rejected: [])
    }

    func loadManifests(from directory: URL) -> [PluginManifest] {
        loadReport(from: directory).loaded
    }

    func loadReport(from directory: URL) -> PluginLoadReport {
        guard let pluginDirectories = try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil
        ) else {
            return PluginLoadReport(loaded: [], rejected: [])
        }

        var loaded: [PluginManifest] = []
        var rejected: [RejectedPluginManifest] = []

        for pluginDirectory in pluginDirectories.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            let manifestURL = pluginDirectory.appendingPathComponent("plugin.json")
            guard FileManager.default.fileExists(atPath: manifestURL.path) else { continue }

            guard let data = try? Data(contentsOf: manifestURL) else {
                rejected.append(RejectedPluginManifest(manifestPath: manifestURL.path, reason: "Manifest could not be read."))
                continue
            }

            let manifest: PluginManifest
            do {
                manifest = try JSONDecoder().decode(PluginManifest.self, from: data)
            } catch {
                rejected.append(RejectedPluginManifest(manifestPath: manifestURL.path, reason: "Manifest JSON could not be decoded: \(error.localizedDescription)"))
                continue
            }

            let errors = PluginManifestValidator.validate(manifest)
            if errors.isEmpty {
                loaded.append(manifest)
            } else {
                rejected.append(RejectedPluginManifest(
                    manifestPath: manifestURL.path,
                    reason: errors.map(\.description).joined(separator: " ")
                ))
            }
        }

        return PluginLoadReport(
            loaded: loaded.sorted { $0.id < $1.id },
            rejected: rejected.sorted { $0.manifestPath < $1.manifestPath }
        )
    }
}
