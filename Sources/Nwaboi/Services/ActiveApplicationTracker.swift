import AppKit

@MainActor
final class ActiveApplicationTracker {
    private(set) var targetApplication: NSRunningApplication?
    private(set) var targetApplicationName = "No target"
    private var observer: NSObjectProtocol?

    func start() {
        captureCurrentFrontmostExternalApplication()

        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self else { return }
            guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            Task { @MainActor in
                self.updateIfExternal(app)
            }
        }
    }

    private func captureCurrentFrontmostExternalApplication() {
        if let app = NSWorkspace.shared.frontmostApplication {
            updateIfExternal(app)
        }
    }

    private func updateIfExternal(_ app: NSRunningApplication) {
        guard app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return }
        guard app.activationPolicy == .regular || app.activationPolicy == .accessory else { return }

        targetApplication = app
        targetApplicationName = app.localizedName ?? app.bundleIdentifier ?? "Unknown app"
    }
}
