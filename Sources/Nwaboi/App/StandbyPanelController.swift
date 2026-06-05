import AppKit
import SwiftUI

@MainActor
final class StandbyPanelController {
    private let panel: NSPanel

    init(appModel: AppModel) {
        let rootView = StandbyRootView(model: appModel)
        let hostingController = NSHostingController(rootView: rootView)

        panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 430, height: 640),
            styleMask: [.titled, .closable, .fullSizeContentView, .utilityWindow],
            backing: .buffered,
            defer: false
        )
        panel.title = "Nwaboi"
        panel.contentViewController = hostingController
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isMovableByWindowBackground = true
        panel.hidesOnDeactivate = false
    }

    func toggle(relativeTo button: NSStatusBarButton?) {
        if panel.isVisible {
            panel.orderOut(nil)
        } else {
            show(relativeTo: button)
        }
    }

    var isVisible: Bool {
        panel.isVisible
    }

    func show(relativeTo button: NSStatusBarButton?) {
        position(relativeTo: button)
        panel.orderFrontRegardless()
        NSApp.activate()
    }

    private func position(relativeTo button: NSStatusBarButton?) {
        let visibleFrame = button?.window?.screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? .zero
        let size = panel.frame.size
        let origin = NSPoint(
            x: visibleFrame.maxX - size.width - 18,
            y: visibleFrame.maxY - size.height - 18
        )
        panel.setFrameOrigin(origin)
    }
}
