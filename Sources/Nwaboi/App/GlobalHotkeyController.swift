import Carbon
import Foundation

@MainActor
final class GlobalHotkeyController {
    private var hotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?
    private let action: @MainActor () -> Void

    init(action: @escaping @MainActor () -> Void) {
        self.action = action
    }

    func start() {
        guard hotKeyRef == nil else { return }

        var eventSpec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let userData = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(
            GetApplicationEventTarget(),
            hotKeyHandler,
            1,
            &eventSpec,
            userData,
            &eventHandlerRef
        )

        let hotKeyID = EventHotKeyID(
            signature: OSType(fourCharCode("NWBO")),
            id: 1
        )

        let modifiers = UInt32(controlKey | optionKey)
        let status = RegisterEventHotKey(
            UInt32(kVK_Space),
            modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )

        if status != noErr {
            hotKeyRef = nil
        }
    }

    func stop() {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }

        if let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
            self.eventHandlerRef = nil
        }
    }

    fileprivate func fire() {
        action()
    }

    private func fourCharCode(_ string: String) -> FourCharCode {
        string.utf8.reduce(0) { result, character in
            (result << 8) + FourCharCode(character)
        }
    }
}

private let hotKeyHandler: EventHandlerUPP = { _, _, userData in
    guard let userData else { return noErr }

    let controller = Unmanaged<GlobalHotkeyController>
        .fromOpaque(userData)
        .takeUnretainedValue()

    Task { @MainActor in
        controller.fire()
    }

    return noErr
}
