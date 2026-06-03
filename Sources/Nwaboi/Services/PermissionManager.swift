import ApplicationServices
import AppKit
import CoreGraphics
import Foundation

final class PermissionManager {
    private let bundleIdentifier = "com.nwaboi.desktop"

    func currentState() -> PermissionState {
        PermissionState(
            screenCaptureAllowed: CGPreflightScreenCaptureAccess(),
            accessibilityAllowed: AXIsProcessTrusted()
        )
    }

    func requestScreenCapturePermission() -> Bool {
        CGRequestScreenCaptureAccess()
    }

    func requestAccessibilityPermission() -> Bool {
        let options = [
            "AXTrustedCheckOptionPrompt": true
        ] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    func openAccessibilitySettings() {
        openSettings(urls: [
            "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility",
            "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Accessibility"
        ])
    }

    func openScreenCaptureSettings() {
        openSettings(urls: [
            "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture",
            "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_ScreenCapture"
        ])
    }

    func openPrivacySettings() {
        openSettings(urls: [
            "x-apple.systempreferences:com.apple.preference.security",
            "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension"
        ])
    }

    func resetPrivacyGrants() {
        resetTCC(service: "Accessibility")
        resetTCC(service: "ScreenCapture")
    }

    private func openSettings(urls: [String]) {
        for urlString in urls {
            guard let url = URL(string: urlString) else { continue }
            if NSWorkspace.shared.open(url) {
                return
            }
        }

        NSWorkspace.shared.openApplication(
            at: URL(fileURLWithPath: "/System/Applications/System Settings.app"),
            configuration: NSWorkspace.OpenConfiguration()
        )
    }

    private func resetTCC(service: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
        process.arguments = ["reset", service, bundleIdentifier]

        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            NSLog("Nwaboi could not reset %@ permission: %@", service, error.localizedDescription)
        }
    }
}
