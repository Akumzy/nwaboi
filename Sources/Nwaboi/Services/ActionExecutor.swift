import AppKit
import ApplicationServices
import CoreGraphics
import Foundation
import NwaboiCore

struct ComputerUseActionExecutionResult {
    let action: ComputerUseAction
    let succeeded: Bool
    let summary: String
}

struct TextFillExecutionResult {
    enum Status {
        case verified
        case attemptedUnverified
        case failed
    }

    let status: Status
    let method: String
    let attempts: [String]
    let observedValue: String?
    let failureReason: String?

    var verified: Bool {
        status == .verified
    }

    var attempted: Bool {
        status == .verified || status == .attemptedUnverified
    }
}

final class ActionExecutor {
    private func setFocusedElementValue(_ text: String) -> Bool {
        let systemWide = AXUIElementCreateSystemWide()
        var value: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(systemWide, kAXFocusedUIElementAttribute as CFString, &value)

        guard error == .success, let value else {
            return false
        }

        let element = value as! AXUIElement
        return setValue(text, on: element)
    }

    func setValue(_ text: String, on element: AXUIElement) -> Bool {
        AXUIElementSetAttributeValue(element, kAXValueAttribute as CFString, text as CFString) == .success
    }

    func replaceFocusedText(_ text: String, targetApp: NSRunningApplication?) -> TextFillExecutionResult {
        let trimmedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var attempts: [String] = []

        if let targetApp {
            guard let focused = focusedElement(in: targetApp),
                  isEditable(focused)
            else {
                return TextFillExecutionResult(
                    status: .failed,
                    method: "target focused lookup",
                    attempts: ["target focused lookup"],
                    observedValue: nil,
                    failureReason: "The target app does not currently expose a focused editable field."
                )
            }

            attempts.append("target-focused accessibility set")
            if setValue(trimmedText, on: focused), value(of: focused) == trimmedText {
                return TextFillExecutionResult(
                    status: .verified,
                    method: "target focused accessibility set",
                    attempts: attempts,
                    observedValue: trimmedText,
                    failureReason: nil
                )
            }

            attempts.append("target-focused keyboard replace")
            keyboardReplaceFocusedText(trimmedText)
            usleep(160_000)
            let observed = value(of: focused)
            if observed == trimmedText {
                return TextFillExecutionResult(
                    status: .verified,
                    method: "target focused keyboard replace",
                    attempts: attempts,
                    observedValue: observed,
                    failureReason: nil
                )
            }

            return TextFillExecutionResult(
                status: .attemptedUnverified,
                method: "target focused keyboard replace",
                attempts: attempts,
                observedValue: observed,
                failureReason: "The target app focused field did not expose the expected value after replacement."
            )
        }

        attempts.append("system focused accessibility set")
        if setFocusedElementValue(trimmedText) {
            return TextFillExecutionResult(
                status: .attemptedUnverified,
                method: "system focused accessibility set",
                attempts: attempts,
                observedValue: nil,
                failureReason: "The focused field could not be verified against the target app."
            )
        }

        attempts.append("system focused paste")
        pasteText(trimmedText)
        return TextFillExecutionResult(
            status: .attemptedUnverified,
            method: "system focused paste",
            attempts: attempts,
            observedValue: nil,
            failureReason: "The paste was sent to the focused field, but the target app did not expose a field to verify."
        )
    }

    func replaceText(on element: AXUIElement, frame: CGRect?, text: String, targetApp: NSRunningApplication?) -> TextFillExecutionResult {
        let trimmedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var attempts: [String] = []

        attempts.append("accessibility focus")
        _ = focus(element)
        usleep(90_000)

        attempts.append("accessibility value set")
        if setValue(trimmedText, on: element) {
            usleep(90_000)
            let observed = value(of: element)
            if observed == trimmedText {
                return TextFillExecutionResult(
                    status: .verified,
                    method: "accessibility value set",
                    attempts: attempts,
                    observedValue: observed,
                    failureReason: nil
                )
            }
        }

        if let frame, frame.width > 1, frame.height > 1 {
            var visualResult = replaceTextVisually(frame: frame, text: trimmedText, targetApp: targetApp)
            attempts.append(contentsOf: visualResult.attempts)
            visualResult = TextFillExecutionResult(
                status: visualResult.status,
                method: visualResult.method,
                attempts: attempts,
                observedValue: visualResult.observedValue,
                failureReason: visualResult.failureReason
            )
            return visualResult
        }

        let observed = value(of: element)
        return TextFillExecutionResult(
            status: .failed,
            method: "accessibility value set",
            attempts: attempts,
            observedValue: observed,
            failureReason: "The field did not accept the accessibility value and has no usable screen frame for a click/paste retry."
        )
    }

    func click(at point: CGPoint) {
        click(at: point, flags: CGEventFlags())
    }

    private func click(at point: CGPoint, button: ComputerUseMouseButton = .left, flags: CGEventFlags) {
        let source = CGEventSource(stateID: .hidSystemState)
        let eventTypes = mouseEventTypes(for: button)
        let cgButton = cgMouseButton(for: button)
        let down = CGEvent(mouseEventSource: source, mouseType: eventTypes.down, mouseCursorPosition: point, mouseButton: cgButton)
        let up = CGEvent(mouseEventSource: source, mouseType: eventTypes.up, mouseCursorPosition: point, mouseButton: cgButton)

        down?.flags = flags
        up?.flags = flags
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }

    func pasteText(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        pressCommandV()
    }

    func copyTextToClipboard(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    func executeComputerUseActions(_ actions: [ComputerUseAction], targetApp: NSRunningApplication? = nil) -> [ComputerUseActionExecutionResult] {
        _ = targetApp?.activate(options: [])
        usleep(120_000)
        return actions.map(executeComputerUseAction)
    }

    func executeComputerUseAction(_ action: ComputerUseAction) -> ComputerUseActionExecutionResult {
        switch action.type {
        case .click:
            guard let point = point(from: action) else {
                return ComputerUseActionExecutionResult(action: action, succeeded: false, summary: "click missing coordinates")
            }
            guard let button = ComputerUseMouseButton.parse(action.button) else {
                return ComputerUseActionExecutionResult(action: action, succeeded: false, summary: "unsupported click button \(action.button ?? "")")
            }
            click(at: point, button: button, flags: eventFlags(from: action.keys))
            return ComputerUseActionExecutionResult(action: action, succeeded: true, summary: "\(button.rawValue)-clicked \(Int(point.x)),\(Int(point.y))")

        case .doubleClick:
            guard let point = point(from: action) else {
                return ComputerUseActionExecutionResult(action: action, succeeded: false, summary: "double click missing coordinates")
            }
            guard let button = ComputerUseMouseButton.parse(action.button) else {
                return ComputerUseActionExecutionResult(action: action, succeeded: false, summary: "unsupported double click button \(action.button ?? "")")
            }
            doubleClick(at: point, button: button, flags: eventFlags(from: action.keys))
            return ComputerUseActionExecutionResult(action: action, succeeded: true, summary: "\(button.rawValue) double-clicked \(Int(point.x)),\(Int(point.y))")

        case .move:
            guard let point = point(from: action) else {
                return ComputerUseActionExecutionResult(action: action, succeeded: false, summary: "move missing coordinates")
            }
            moveMouse(to: point)
            return ComputerUseActionExecutionResult(action: action, succeeded: true, summary: "moved pointer to \(Int(point.x)),\(Int(point.y))")

        case .scroll:
            guard let scrollDelta = action.scrollDeltaForExecution else {
                return ComputerUseActionExecutionResult(action: action, succeeded: false, summary: "scroll missing delta")
            }
            if let point = point(from: action) {
                moveMouse(to: point)
                usleep(60_000)
            }
            scroll(deltaX: scrollDelta.deltaX, deltaY: scrollDelta.deltaY, flags: eventFlags(from: action.keys))
            return ComputerUseActionExecutionResult(
                action: action,
                succeeded: true,
                summary: "scrolled dx:\(Int(scrollDelta.deltaX)) dy:\(Int(scrollDelta.deltaY))"
            )

        case .drag:
            guard action.path.count >= 2 else {
                return ComputerUseActionExecutionResult(action: action, succeeded: false, summary: "drag missing path")
            }
            guard let button = ComputerUseMouseButton.parse(action.button) else {
                return ComputerUseActionExecutionResult(action: action, succeeded: false, summary: "unsupported drag button \(action.button ?? "")")
            }
            drag(path: action.path.map { CGPoint(x: $0.x, y: $0.y) }, button: button, flags: eventFlags(from: action.keys))
            return ComputerUseActionExecutionResult(action: action, succeeded: true, summary: "\(button.rawValue)-dragged through \(action.path.count) points")

        case .typeText:
            guard let text = action.textForTyping else {
                return ComputerUseActionExecutionResult(action: action, succeeded: false, summary: "type missing text")
            }
            pasteText(text)
            return ComputerUseActionExecutionResult(action: action, succeeded: true, summary: "typed \(text.count) characters")

        case .keyPress:
            let keySummary = action.keys.joined(separator: "+")
            guard pressKeys(action.keys) else {
                return ComputerUseActionExecutionResult(action: action, succeeded: false, summary: "unsupported keypress \(keySummary)")
            }
            return ComputerUseActionExecutionResult(action: action, succeeded: true, summary: "pressed \(keySummary)")

        case .screenshot:
            return ComputerUseActionExecutionResult(action: action, succeeded: true, summary: "captured screenshot request")

        case .wait:
            let durationMS = min(max(action.durationMS ?? 700, 100), 5_000)
            usleep(useconds_t(durationMS * 1_000))
            return ComputerUseActionExecutionResult(action: action, succeeded: true, summary: "waited \(durationMS)ms")
        }
    }

    func replaceTextVisually(frame: CGRect, text: String, targetApp: NSRunningApplication?) -> TextFillExecutionResult {
        let trimmedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var attempts: [String] = []
        var lastObserved: String?

        _ = targetApp?.activate(options: [])
        usleep(120_000)

        for (index, point) in clickPoints(in: frame).enumerated() {
            attempts.append("visual click \(index + 1)")
            click(at: point)
            usleep(180_000)

            let focused = focusedElement(in: targetApp) ?? focusedElement(in: nil)
            let focusedIsEditableTarget = focused.map { focused in
                isEditable(focused) && focusedElement(focused, matchesTargetFrame: frame)
            } ?? false

            if focusedIsEditableTarget, let focused {
                attempts.append("keyboard replace after visual click \(index + 1)")
                keyboardReplaceFocusedText(trimmedText)
                usleep(180_000)

                lastObserved = value(of: focused)
                if lastObserved == trimmedText {
                    return TextFillExecutionResult(
                        status: .verified,
                        method: "visual click \(index + 1) keyboard replace",
                        attempts: attempts,
                        observedValue: lastObserved,
                        failureReason: nil
                    )
                }

                attempts.append("accessibility set after visual click \(index + 1)")
                if setValue(trimmedText, on: focused) {
                    usleep(120_000)
                    lastObserved = value(of: focused)
                    if lastObserved == trimmedText {
                        return TextFillExecutionResult(
                            status: .verified,
                            method: "visual click \(index + 1) accessibility set",
                            attempts: attempts,
                            observedValue: lastObserved,
                            failureReason: nil
                        )
                    }
                }
            }

            attempts.append("keyboard replace after visual click \(index + 1) without AX verification")
            keyboardReplaceFocusedText(trimmedText)
            usleep(180_000)

            if let focused = focusedElement(in: targetApp) ?? focusedElement(in: nil) {
                lastObserved = value(of: focused)
                if lastObserved == trimmedText {
                    return TextFillExecutionResult(
                        status: .verified,
                        method: "visual click \(index + 1) keyboard replace",
                        attempts: attempts,
                        observedValue: lastObserved,
                        failureReason: nil
                    )
                }
            }

            return TextFillExecutionResult(
                status: .attemptedUnverified,
                method: "visual click \(index + 1) keyboard replace",
                attempts: attempts,
                observedValue: lastObserved,
                failureReason: "The field was clicked and text was sent, but Chrome did not expose a matching editable value for confirmation."
            )
        }

        return TextFillExecutionResult(
            status: .failed,
            method: "visual click",
            attempts: attempts,
            observedValue: lastObserved,
            failureReason: "The click attempts did not focus an editable field in the target app."
        )
    }

    func focus(_ element: AXUIElement) -> Bool {
        AXUIElementSetAttributeValue(element, kAXFocusedAttribute as CFString, kCFBooleanTrue) == .success
    }

    private func focusedElement(in targetApp: NSRunningApplication?) -> AXUIElement? {
        if let targetApp {
            let appElement = AXUIElementCreateApplication(targetApp.processIdentifier)
            var value: CFTypeRef?
            let error = AXUIElementCopyAttributeValue(appElement, kAXFocusedUIElementAttribute as CFString, &value)
            guard error == .success, let value else {
                return nil
            }
            return (value as! AXUIElement)
        }

        let systemWide = AXUIElementCreateSystemWide()
        var value: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(systemWide, kAXFocusedUIElementAttribute as CFString, &value)
        guard error == .success, let value else {
            return nil
        }
        return (value as! AXUIElement)
    }

    private func focusedElement(_ element: AXUIElement, matchesTargetFrame targetFrame: CGRect) -> Bool {
        guard let focusedFrame = frame(of: element) else {
            return false
        }

        let expandedFrame = targetFrame.insetBy(dx: -48, dy: -22)
        return expandedFrame.intersects(focusedFrame)
            || expandedFrame.contains(CGPoint(x: focusedFrame.midX, y: focusedFrame.midY))
            || focusedFrame.contains(CGPoint(x: targetFrame.midX, y: targetFrame.midY))
    }

    private func isEditable(_ element: AXUIElement) -> Bool {
        guard let role = stringAttribute(element, kAXRoleAttribute as CFString) else {
            return false
        }

        return role == (kAXTextFieldRole as String)
            || role == (kAXTextAreaRole as String)
            || role == (kAXComboBoxRole as String)
    }

    private func value(of element: AXUIElement) -> String? {
        stringAttribute(element, kAXValueAttribute as CFString)
    }

    private func stringAttribute(_ element: AXUIElement, _ attribute: CFString) -> String? {
        var value: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(element, attribute, &value)
        guard error == .success, let value else { return nil }

        if let string = value as? String {
            return string.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        if CFGetTypeID(value) == CFNumberGetTypeID(), let number = value as? NSNumber {
            return number.stringValue
        }

        return nil
    }

    private func frame(of element: AXUIElement) -> CGRect? {
        guard let position = pointAttribute(element, kAXPositionAttribute as CFString),
              let size = sizeAttribute(element, kAXSizeAttribute as CFString)
        else {
            return nil
        }

        return CGRect(origin: position, size: size)
    }

    private func pointAttribute(_ element: AXUIElement, _ attribute: CFString) -> CGPoint? {
        var value: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(element, attribute, &value)
        guard error == .success,
              let value,
              CFGetTypeID(value) == AXValueGetTypeID()
        else {
            return nil
        }

        let axValue = value as! AXValue
        var point = CGPoint.zero
        guard AXValueGetType(axValue) == .cgPoint,
              AXValueGetValue(axValue, .cgPoint, &point)
        else {
            return nil
        }

        return point
    }

    private func sizeAttribute(_ element: AXUIElement, _ attribute: CFString) -> CGSize? {
        var value: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(element, attribute, &value)
        guard error == .success,
              let value,
              CFGetTypeID(value) == AXValueGetTypeID()
        else {
            return nil
        }

        let axValue = value as! AXValue
        var size = CGSize.zero
        guard AXValueGetType(axValue) == .cgSize,
              AXValueGetValue(axValue, .cgSize, &size)
        else {
            return nil
        }

        return size
    }

    private func clickPoints(in frame: CGRect) -> [CGPoint] {
        let leftInset = min(max(frame.width * 0.18, 22), 54)
        let rightInset = min(max(frame.width * 0.14, 20), 48)
        return [
            CGPoint(x: frame.minX + leftInset, y: frame.midY),
            CGPoint(x: frame.midX, y: frame.midY),
            CGPoint(x: frame.maxX - rightInset, y: frame.midY),
            CGPoint(x: frame.minX + leftInset, y: frame.minY + frame.height * 0.35),
            CGPoint(x: frame.minX + leftInset, y: frame.minY + frame.height * 0.65)
        ]
    }

    private func point(from action: ComputerUseAction) -> CGPoint? {
        guard let x = action.x,
              let y = action.y
        else {
            return nil
        }

        return CGPoint(x: x, y: y)
    }

    private func doubleClick(at point: CGPoint, button: ComputerUseMouseButton = .left, flags: CGEventFlags = CGEventFlags()) {
        click(at: point, button: button, flags: flags)
        usleep(80_000)
        click(at: point, button: button, flags: flags)
    }

    private func drag(path: [CGPoint], button: ComputerUseMouseButton = .left, flags: CGEventFlags = CGEventFlags()) {
        guard let first = path.first else { return }
        let source = CGEventSource(stateID: .hidSystemState)
        let eventTypes = mouseEventTypes(for: button)
        let cgButton = cgMouseButton(for: button)
        moveMouse(to: first)
        usleep(80_000)

        let down = CGEvent(mouseEventSource: source, mouseType: eventTypes.down, mouseCursorPosition: first, mouseButton: cgButton)
        down?.flags = flags
        down?.post(tap: .cghidEventTap)
        usleep(80_000)

        for point in path.dropFirst() {
            let move = CGEvent(mouseEventSource: source, mouseType: eventTypes.dragged, mouseCursorPosition: point, mouseButton: cgButton)
            move?.flags = flags
            move?.post(tap: .cghidEventTap)
            usleep(35_000)
        }

        let last = path.last ?? first
        let up = CGEvent(mouseEventSource: source, mouseType: eventTypes.up, mouseCursorPosition: last, mouseButton: cgButton)
        up?.flags = flags
        up?.post(tap: .cghidEventTap)
    }

    private func cgMouseButton(for button: ComputerUseMouseButton) -> CGMouseButton {
        switch button {
        case .left:
            return .left
        case .right:
            return .right
        case .middle:
            return .center
        }
    }

    private func mouseEventTypes(for button: ComputerUseMouseButton) -> (down: CGEventType, up: CGEventType, dragged: CGEventType) {
        switch button {
        case .left:
            return (.leftMouseDown, .leftMouseUp, .leftMouseDragged)
        case .right:
            return (.rightMouseDown, .rightMouseUp, .rightMouseDragged)
        case .middle:
            return (.otherMouseDown, .otherMouseUp, .otherMouseDragged)
        }
    }

    private func moveMouse(to point: CGPoint) {
        let source = CGEventSource(stateID: .hidSystemState)
        let event = CGEvent(mouseEventSource: source, mouseType: .mouseMoved, mouseCursorPosition: point, mouseButton: .left)
        event?.post(tap: .cghidEventTap)
    }

    private func scroll(deltaX: Double, deltaY: Double, flags: CGEventFlags = CGEventFlags()) {
        let source = CGEventSource(stateID: .hidSystemState)
        let event = CGEvent(
            scrollWheelEvent2Source: source,
            units: .pixel,
            wheelCount: 2,
            wheel1: scrollWheelValue(from: deltaY),
            wheel2: scrollWheelValue(from: deltaX),
            wheel3: 0
        )
        event?.flags = flags
        event?.post(tap: .cghidEventTap)
    }

    private func scrollWheelValue(from delta: Double) -> Int32 {
        if delta == 0 {
            return 0
        }

        let rounded = delta.rounded(.toNearestOrAwayFromZero)
        if rounded == 0 {
            return delta > 0 ? 1 : -1
        }

        return Int32(max(min(rounded, Double(Int32.max)), Double(Int32.min)))
    }

    private func pressKeys(_ keys: [String]) -> Bool {
        let normalizedKeys = keys.map(normalizedKeyName)
        var nonModifierKeys: [String] = []

        for key in normalizedKeys {
            if isModifierKey(key) == false {
                nonModifierKeys.append(key)
            }
        }

        guard let key = nonModifierKeys.last,
              let keyCode = keyCode(for: key)
        else {
            return false
        }

        postKey(keyCode, flags: eventFlags(from: keys))
        return true
    }

    private func eventFlags(from keys: [String]) -> CGEventFlags {
        var flags = CGEventFlags()

        for key in keys.map(normalizedKeyName) {
            switch key {
            case "command", "cmd", "meta", "super":
                flags.insert(.maskCommand)
            case "control", "ctrl":
                flags.insert(.maskControl)
            case "option", "alt":
                flags.insert(.maskAlternate)
            case "shift":
                flags.insert(.maskShift)
            default:
                continue
            }
        }

        return flags
    }

    private func normalizedKeyName(_ key: String) -> String {
        key
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "_", with: "")
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: " ", with: "")
    }

    private func isModifierKey(_ key: String) -> Bool {
        switch key {
        case "command", "cmd", "meta", "super", "control", "ctrl", "option", "alt", "shift":
            return true
        default:
            return false
        }
    }

    private func postKey(_ keyCode: CGKeyCode, flags: CGEventFlags) {
        let source = CGEventSource(stateID: .hidSystemState)
        let down = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true)
        let up = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false)
        down?.flags = flags
        up?.flags = flags
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }

    private func keyCode(for key: String) -> CGKeyCode? {
        let map: [String: CGKeyCode] = [
            "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7,
            "c": 8, "v": 9, "b": 11, "q": 12, "w": 13, "e": 14, "r": 15,
            "y": 16, "t": 17, "1": 18, "2": 19, "3": 20, "4": 21, "6": 22,
            "5": 23, "=": 24, "9": 25, "7": 26, "-": 27, "8": 28, "0": 29,
            "]": 30, "o": 31, "u": 32, "[": 33, "i": 34, "p": 35, "l": 37,
            "j": 38, "'": 39, "k": 40, ";": 41, "\\": 42, ",": 43, "/": 44,
            "n": 45, "m": 46, ".": 47, "`": 50,
            "return": 36, "enter": 36, "tab": 48, "space": 49, "escape": 53, "esc": 53,
            "delete": 51, "backspace": 51, "forwarddelete": 117,
            "home": 115, "end": 119, "pageup": 116, "pagedown": 121,
            "left": 123, "arrowleft": 123, "right": 124, "arrowright": 124,
            "down": 125, "arrowdown": 125, "up": 126, "arrowup": 126
        ]
        return map[key]
    }

    private func keyboardReplaceFocusedText(_ text: String) {
        pressCommandA()
        usleep(70_000)
        pasteText(text)
    }

    private func pressCommandV() {
        let source = CGEventSource(stateID: .hidSystemState)
        let keyCodeV: CGKeyCode = 9

        let down = CGEvent(keyboardEventSource: source, virtualKey: keyCodeV, keyDown: true)
        down?.flags = .maskCommand

        let up = CGEvent(keyboardEventSource: source, virtualKey: keyCodeV, keyDown: false)
        up?.flags = .maskCommand

        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }

    private func pressCommandA() {
        let source = CGEventSource(stateID: .hidSystemState)
        let keyCodeA: CGKeyCode = 0

        let down = CGEvent(keyboardEventSource: source, virtualKey: keyCodeA, keyDown: true)
        down?.flags = .maskCommand

        let up = CGEvent(keyboardEventSource: source, virtualKey: keyCodeA, keyDown: false)
        up?.flags = .maskCommand

        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }
}
