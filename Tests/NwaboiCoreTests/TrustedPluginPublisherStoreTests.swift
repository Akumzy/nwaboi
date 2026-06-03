import Foundation
import Testing
@testable import NwaboiCore

@Test func trustedPluginPublisherStorePersistsPublishers() throws {
    let fileURL = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString)
        .appendingPathComponent("trusted-plugin-publishers.json")
    let store = TrustedPluginPublisherStore(fileURL: fileURL)
    let publisher = TrustedPluginPublisher(
        keyID: "publisher",
        displayName: "Publisher",
        publicKeyBase64: "public-key"
    )

    try store.savePublishers([publisher])

    #expect(try store.loadPublishers() == [publisher])
}

@Test func trustedPluginPublisherStoreDropsEmptyTrustRoots() throws {
    let fileURL = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString)
        .appendingPathComponent("trusted-plugin-publishers.json")
    let json = """
    {
      "publishers": [
        { "keyID": "", "displayName": "Empty", "publicKeyBase64": "public-key" },
        { "keyID": "publisher", "displayName": "Publisher", "publicKeyBase64": "" }
      ]
    }
    """

    try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    try json.write(to: fileURL, atomically: true, encoding: .utf8)

    #expect(try TrustedPluginPublisherStore(fileURL: fileURL).loadPublishers().isEmpty)
}
