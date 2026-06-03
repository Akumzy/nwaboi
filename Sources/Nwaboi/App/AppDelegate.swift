import AppKit
import Combine
import NwaboiCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?
    private var panelController: StandbyPanelController?
    private var appModel: AppModel?
    private var hotkeyController: GlobalHotkeyController?
    private var sessionHeartbeatTimer: Timer?
    private var cancellables = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        let model = AppModel()
        let controller = StandbyPanelController(appModel: model)
        appModel = model
        panelController = controller

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem = item

        if let button = item.button {
            button.image = statusImage(symbolName: "sparkles", accessibilityDescription: "Nwaboi standby")
            button.imagePosition = .imageOnly
            button.target = self
            button.action = #selector(togglePanel)
        }
        updateStatusItem(for: model.captureStatus)

        let hotkey = GlobalHotkeyController { [weak self] in
            self?.togglePanel()
        }
        hotkey.start()
        hotkeyController = hotkey

        model.$captureStatus
            .removeDuplicates()
            .sink { [weak self] status in
                self?.updateStatusItem(for: status)
            }
            .store(in: &cancellables)

        Task {
            await model.bootstrap()
        }

        sessionHeartbeatTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak model] _ in
            Task { @MainActor in
                model?.heartbeatSessionHealth()
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        sessionHeartbeatTimer?.invalidate()
        cancellables.removeAll()
        appModel?.endSessionHealth()
        hotkeyController?.stop()
    }

    @objc private func togglePanel() {
        panelController?.toggle(relativeTo: statusItem?.button)
    }

    private func updateStatusItem(for status: CaptureStatus) {
        guard let button = statusItem?.button else { return }

        let descriptor = MenuBarStatusPresentation.descriptor(
            state: menuBarCaptureState(for: status),
            stateLabel: status.stateLabel,
            modeLabel: status.modeLabel,
            captureCount: status.captureCount,
            lastReadDescription: lastReadDescription(for: status)
        )

        button.image = statusImage(
            symbolName: descriptor.symbolName,
            accessibilityDescription: descriptor.accessibilityDescription
        )
        button.contentTintColor = nil
        button.toolTip = descriptor.tooltip
    }

    private func statusImage(symbolName: String, accessibilityDescription: String) -> NSImage? {
        let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: accessibilityDescription)
        image?.isTemplate = true
        return image
    }

    private func menuBarCaptureState(for status: CaptureStatus) -> MenuBarCaptureState {
        switch status.state {
        case .idle:
            return status.lastCapturedAt == nil ? .standby : .idle
        case .capturing:
            return .reading
        case .failed:
            return .failed
        }
    }

    private func lastReadDescription(for status: CaptureStatus) -> String? {
        guard let lastCapturedAt = status.lastCapturedAt else { return nil }

        let size = status.lastCaptureSize ?? "unknown size"
        return "Last read \(lastCapturedAt.formatted(date: .omitted, time: .shortened)) · \(size)"
    }
}
