import Foundation
import Testing
@testable import NwaboiCore

@Test func supportBundleExporterCopiesOnlySafeFilesAndCrashReports() throws {
    let root = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString, isDirectory: true)
    let appSupport = root.appendingPathComponent("support", isDirectory: true)
    let crashReports = root.appendingPathComponent("crashes", isDirectory: true)
    let output = root.appendingPathComponent("output", isDirectory: true)
    let home = root.appendingPathComponent("home", isDirectory: true)

    try FileManager.default.createDirectory(at: appSupport, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: crashReports, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

    try #"{"event":"ok","path":"/tmp"}"#.write(to: appSupport.appendingPathComponent("diagnostics-log.jsonl"), atomically: true, encoding: .utf8)
    try #"{"fullName":"Akuma","email":"akuma@example.com"}"#.write(to: appSupport.appendingPathComponent("profile.json"), atomically: true, encoding: .utf8)
    try #"secret"#.write(to: appSupport.appendingPathComponent("config.json"), atomically: true, encoding: .utf8)

    let crash = crashReports.appendingPathComponent("Nwaboi-2026-06-03.crash")
    try "Path: \(home.path)/Library/Application Support/Nwaboi\nEmail: akuma@example.com\nKey: sk-testSECRETSECRET".write(
        to: crash,
        atomically: true,
        encoding: .utf8
    )
    try "other".write(to: crashReports.appendingPathComponent("OtherApp.crash"), atomically: true, encoding: .utf8)

    let exporter = SupportBundleExporter(
        appSupportURL: appSupport,
        crashReportsURL: crashReports,
        outputBaseURL: output,
        homeDirectory: home,
        now: { Date(timeIntervalSince1970: 1_780_000_000) }
    )

    let result = try exporter.export()
    let exportedNames = Set(result.copiedFiles)

    #expect(exportedNames.contains("diagnostics-log.jsonl"))
    #expect(exportedNames.contains("crash-reports/Nwaboi-2026-06-03.crash"))
    #expect(exportedNames.contains("manifest.json"))
    #expect(FileManager.default.fileExists(atPath: result.bundleURL.appendingPathComponent("profile.json").path) == false)
    #expect(FileManager.default.fileExists(atPath: result.bundleURL.appendingPathComponent("config.json").path) == false)
    #expect(FileManager.default.fileExists(atPath: result.bundleURL.appendingPathComponent("crash-reports/OtherApp.crash").path) == false)

    let crashText = try String(contentsOf: result.bundleURL.appendingPathComponent("crash-reports/Nwaboi-2026-06-03.crash"), encoding: .utf8)
    #expect(crashText.contains(home.path) == false)
    #expect(crashText.contains("akuma@example.com") == false)
    #expect(crashText.contains("sk-testSECRETSECRET") == false)
    #expect(crashText.contains("~") == true)
}

@Test func supportBundleRedactorRedactsHomeEmailAndAPIKeys() {
    let home = URL(fileURLWithPath: "/Users/akuma")
    let input = "Home /Users/akuma/App token sk-abc123456789012345 email dev@example.com bearer Bearer abcdefghijklmno"

    let output = SupportBundleRedactor.redact(input, homeDirectory: home)

    #expect(output.contains("/Users/akuma") == false)
    #expect(output.contains("dev@example.com") == false)
    #expect(output.contains("sk-abc123456789012345") == false)
    #expect(output.contains("Bearer abcdefghijklmno") == false)
    #expect(output.contains("~") == true)
}

@Test func supportBundleArchiverCreatesZipArchive() throws {
    let root = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString, isDirectory: true)
    let bundle = root.appendingPathComponent("Nwaboi Support Test", isDirectory: true)
    try FileManager.default.createDirectory(at: bundle, withIntermediateDirectories: true)
    try #"{"includedFiles":[]}"#.write(to: bundle.appendingPathComponent("manifest.json"), atomically: true, encoding: .utf8)

    let result = try SupportBundleArchiver.archive(bundle)

    #expect(result.bundleURL == bundle)
    #expect(result.archiveURL.pathExtension == "zip")
    #expect(FileManager.default.fileExists(atPath: result.archiveURL.path))
    #expect((try Data(contentsOf: result.archiveURL)).isEmpty == false)
}

@Test func supportBundleUploadRequestUsesZipPostWithoutBody() throws {
    let endpoint = try #require(URL(string: "https://support.example.test/nwaboi"))
    let archive = URL(fileURLWithPath: "/tmp/Nwaboi Support Test.zip")

    let request = try SupportBundleUploadRequestBuilder.make(endpoint: endpoint, archiveURL: archive)

    #expect(request.url == endpoint)
    #expect(request.httpMethod == "POST")
    #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/zip")
    #expect(request.value(forHTTPHeaderField: "X-Nwaboi-Support-Archive") == "Nwaboi Support Test.zip")
    #expect(request.httpBody == nil)
}
