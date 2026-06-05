import AppKit
import Combine
import NwaboiCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem?
    private var statusMenu: NSMenu?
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
        }
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusMenu = menu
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

    @objc private func showPanelFromMenu() {
        panelController?.show(relativeTo: statusItem?.button)
    }

    @objc private func startNewChatFromMenu() {
        appModel?.startNewChat()
        panelController?.show(relativeTo: statusItem?.button)
    }

    @objc private func openChatSessionFromMenu(_ sender: NSMenuItem) {
        guard let rawID = sender.representedObject as? String,
              let id = UUID(uuidString: rawID)
        else {
            return
        }

        appModel?.openChatSession(id: id)
        panelController?.show(relativeTo: statusItem?.button)
    }

    @objc private func showSettingsFromMenu() {
        panelController?.show(relativeTo: statusItem?.button)
        appModel?.requestSettingsPresentation()
    }

    @objc private func quitFromMenu() {
        appModel?.quit()
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        rebuildStatusMenu(menu)
    }

    private func rebuildStatusMenu(_ menu: NSMenu) {
        menu.removeAllItems()

        let showItem = NSMenuItem(
            title: panelController?.isVisible == true ? "Show Nwaboi" : "Open Nwaboi",
            action: #selector(showPanelFromMenu),
            keyEquivalent: ""
        )
        showItem.target = self
        menu.addItem(showItem)

        let newChatItem = NSMenuItem(title: "New Chat", action: #selector(startNewChatFromMenu), keyEquivalent: "n")
        newChatItem.target = self
        menu.addItem(newChatItem)

        let historyItem = NSMenuItem(title: "Chat History", action: nil, keyEquivalent: "")
        let historyMenu = NSMenu()
        let sessions = appModel?.chatSessions ?? []
        if sessions.isEmpty {
            let emptyItem = NSMenuItem(title: "No previous chats", action: nil, keyEquivalent: "")
            emptyItem.isEnabled = false
            historyMenu.addItem(emptyItem)
        } else {
            for session in sessions {
                let item = NSMenuItem(
                    title: session.menuTitle,
                    action: #selector(openChatSessionFromMenu(_:)),
                    keyEquivalent: ""
                )
                item.target = self
                item.representedObject = session.id.uuidString
                item.state = session.id == appModel?.activeChatSessionID ? .on : .off
                historyMenu.addItem(item)
            }
        }
        historyItem.submenu = historyMenu
        menu.addItem(historyItem)

        menu.addItem(.separator())

        let settingsItem = NSMenuItem(title: "Settings", action: #selector(showSettingsFromMenu), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit Nwaboi", action: #selector(quitFromMenu), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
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
