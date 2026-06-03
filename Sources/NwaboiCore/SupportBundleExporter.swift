import Foundation

public struct SupportBundleExportResult: Equatable, Sendable {
    public let bundleURL: URL
    public let copiedFiles: [String]
    public let skippedFiles: [String]

    public init(bundleURL: URL, copiedFiles: [String], skippedFiles: [String]) {
        self.bundleURL = bundleURL
        self.copiedFiles = copiedFiles
        self.skippedFiles = skippedFiles
    }
}

public struct SupportBundleArchiveResult: Equatable, Sendable {
    public let archiveURL: URL
    public let bundleURL: URL

    public init(archiveURL: URL, bundleURL: URL) {
        self.archiveURL = archiveURL
        self.bundleURL = bundleURL
    }
}

public enum SupportBundleArchiveError: Error, Equatable, LocalizedError {
    case bundleMissing(String)
    case archiveCommandFailed(Int32)
    case archiveMissing(String)

    public var errorDescription: String? {
        switch self {
        case .bundleMissing(let path):
            return "Support bundle does not exist at \(path)."
        case .archiveCommandFailed(let status):
            return "Support bundle archive command failed with status \(status)."
        case .archiveMissing(let path):
            return "Support bundle archive was not created at \(path)."
        }
    }
}

public enum SupportBundleArchiver {
    public static func archive(_ bundleURL: URL) throws -> SupportBundleArchiveResult {
        guard FileManager.default.fileExists(atPath: bundleURL.path) else {
            throw SupportBundleArchiveError.bundleMissing(bundleURL.path)
        }

        let archiveURL = bundleURL.deletingLastPathComponent()
            .appendingPathComponent(bundleURL.lastPathComponent + ".zip")

        if FileManager.default.fileExists(atPath: archiveURL.path) {
            try FileManager.default.removeItem(at: archiveURL)
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        process.currentDirectoryURL = bundleURL.deletingLastPathComponent()
        process.arguments = [
            "-c",
            "-k",
            "--keepParent",
            bundleURL.lastPathComponent,
            archiveURL.path
        ]

        try process.run()
        process.waitUntilExit()

        guard process.terminationStatus == 0 else {
            throw SupportBundleArchiveError.archiveCommandFailed(process.terminationStatus)
        }

        guard FileManager.default.fileExists(atPath: archiveURL.path) else {
            throw SupportBundleArchiveError.archiveMissing(archiveURL.path)
        }

        return SupportBundleArchiveResult(archiveURL: archiveURL, bundleURL: bundleURL)
    }
}

public struct SupportBundleUploadRequest: Equatable, Sendable {
    public let endpoint: URL
    public let archiveURL: URL
    public let archiveData: Data
    public let contentType: String

    public init(endpoint: URL, archiveURL: URL, archiveData: Data, contentType: String = "application/zip") {
        self.endpoint = endpoint
        self.archiveURL = archiveURL
        self.archiveData = archiveData
        self.contentType = contentType
    }
}

public enum SupportBundleUploadRequestBuilder {
    public static func make(endpoint: URL, archiveURL: URL) throws -> URLRequest {
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 60
        request.setValue("application/zip", forHTTPHeaderField: "Content-Type")
        request.setValue(archiveURL.lastPathComponent, forHTTPHeaderField: "X-Nwaboi-Support-Archive")
        return request
    }
}

public final class SupportBundleExporter {
    private let appSupportURL: URL
    private let crashReportsURL: URL
    private let outputBaseURL: URL
    private let fileManager: FileManager
    private let now: () -> Date
    private let homeDirectory: URL

    public init(
        appSupportURL: URL = SupportBundleExporter.defaultAppSupportURL(),
        crashReportsURL: URL = SupportBundleExporter.defaultCrashReportsURL(),
        outputBaseURL: URL = SupportBundleExporter.defaultOutputBaseURL(),
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        fileManager: FileManager = .default,
        now: @escaping () -> Date = Date.init
    ) {
        self.appSupportURL = appSupportURL
        self.crashReportsURL = crashReportsURL
        self.outputBaseURL = outputBaseURL
        self.homeDirectory = homeDirectory
        self.fileManager = fileManager
        self.now = now
    }

    public static func defaultAppSupportURL() -> URL {
        let baseURL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        return baseURL.appendingPathComponent("Nwaboi", isDirectory: true)
    }

    public static func defaultCrashReportsURL() -> URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Logs/DiagnosticReports", isDirectory: true)
    }

    public static func defaultOutputBaseURL() -> URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Desktop", isDirectory: true)
    }

    public func export() throws -> SupportBundleExportResult {
        let bundleURL = outputBaseURL
            .appendingPathComponent("Nwaboi Support \(timestampString())", isDirectory: true)

        try fileManager.createDirectory(at: bundleURL, withIntermediateDirectories: true)

        var copied: [String] = []
        var skipped: [String] = []

        for fileName in safeAppSupportFileNames {
            let source = appSupportURL.appendingPathComponent(fileName)
            let destination = bundleURL.appendingPathComponent(fileName)

            if try copyRedactedTextFileIfPresent(from: source, to: destination) {
                copied.append(fileName)
            } else {
                skipped.append(fileName)
            }
        }

        let crashDestination = bundleURL.appendingPathComponent("crash-reports", isDirectory: true)
        let crashFiles = try recentNwaboiCrashReports(limit: 5)
        if crashFiles.isEmpty == false {
            try fileManager.createDirectory(at: crashDestination, withIntermediateDirectories: true)
        }

        for crashFile in crashFiles {
            let destination = crashDestination.appendingPathComponent(crashFile.lastPathComponent)
            if try copyRedactedTextFileIfPresent(from: crashFile, to: destination) {
                copied.append("crash-reports/\(crashFile.lastPathComponent)")
            }
        }

        let manifest = SupportBundleManifest(
            createdAt: now(),
            includedFiles: copied.sorted(),
            skippedFiles: skipped.sorted(),
            note: "Profile fields, API keys, screenshots, prompts, responses, and Keychain items are not included."
        )
        try writeManifest(manifest, to: bundleURL.appendingPathComponent("manifest.json"))
        copied.append("manifest.json")

        return SupportBundleExportResult(
            bundleURL: bundleURL,
            copiedFiles: copied.sorted(),
            skippedFiles: skipped.sorted()
        )
    }

    private let safeAppSupportFileNames = [
        "diagnostics-log.jsonl",
        "session-health.json",
        "state.json",
        "plugin-approvals.json",
        "trusted-plugin-publishers.json",
        "audit-log.jsonl"
    ]

    private func copyRedactedTextFileIfPresent(from source: URL, to destination: URL) throws -> Bool {
        guard fileManager.fileExists(atPath: source.path) else { return false }

        let data = try Data(contentsOf: source)
        guard let text = String(data: data, encoding: .utf8) else { return false }
        let redacted = SupportBundleRedactor.redact(text, homeDirectory: homeDirectory)
        try redacted.data(using: .utf8)?.write(to: destination, options: .atomic)
        return true
    }

    private func recentNwaboiCrashReports(limit: Int) throws -> [URL] {
        guard fileManager.fileExists(atPath: crashReportsURL.path) else { return [] }

        let urls = try fileManager.contentsOfDirectory(
            at: crashReportsURL,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        )

        return urls
            .filter { url in
                let name = url.lastPathComponent
                let allowedExtension = ["crash", "ips", "diag"].contains(url.pathExtension)
                return allowedExtension && name.hasPrefix("Nwaboi")
            }
            .sorted { lhs, rhs in
                modificationDate(for: lhs) > modificationDate(for: rhs)
            }
            .prefix(max(0, limit))
            .map { $0 }
    }

    private func modificationDate(for url: URL) -> Date {
        let values = try? url.resourceValues(forKeys: [.contentModificationDateKey])
        return values?.contentModificationDate ?? .distantPast
    }

    private func writeManifest(_ manifest: SupportBundleManifest, to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(manifest)
        try data.write(to: url, options: .atomic)
    }

    private func timestampString() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd HH-mm-ss"
        return formatter.string(from: now())
    }
}

private struct SupportBundleManifest: Codable, Equatable {
    let createdAt: Date
    let includedFiles: [String]
    let skippedFiles: [String]
    let note: String
}

public enum SupportBundleRedactor {
    public static func redact(_ text: String, homeDirectory: URL) -> String {
        var redacted = text.replacingOccurrences(of: homeDirectory.path, with: "~")
        redacted = replace(pattern: #"sk-[A-Za-z0-9_\-]{12,}"#, in: redacted, with: "[redacted-api-key]")
        redacted = replace(pattern: #"(?i)bearer\s+[A-Za-z0-9._\-]{12,}"#, in: redacted, with: "Bearer [redacted]")
        redacted = replace(pattern: #"[A-Z0-9._%+\-]+@[A-Z0-9.\-]+\.[A-Z]{2,}"#, in: redacted, with: "[redacted-email]", options: [.caseInsensitive])
        return redacted
    }

    private static func replace(
        pattern: String,
        in text: String,
        with replacement: String,
        options: NSRegularExpression.Options = []
    ) -> String {
        guard let expression = try? NSRegularExpression(pattern: pattern, options: options) else {
            return text
        }

        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return expression.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: replacement)
    }
}
