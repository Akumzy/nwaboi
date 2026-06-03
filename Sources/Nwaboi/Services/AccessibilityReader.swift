import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

enum AccessibilityReaderError: LocalizedError {
    case permissionDenied
    case missingWindow

    var errorDescription: String? {
        switch self {
        case .permissionDenied:
            return "Accessibility permission is not granted."
        case .missingWindow:
            return "The target app has no readable focused window."
        }
    }
}

final class AccessibilityReader {
    private let maxDepth = 7
    private let maxChildrenPerElement = 80

    func snapshot(for app: NSRunningApplication) throws -> AppSnapshot {
        guard AXIsProcessTrusted() else {
            throw AccessibilityReaderError.permissionDenied
        }

        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        let focusedWindow = try focusedWindowElement(for: appElement)
        let windowSnapshot = snapshot(element: focusedWindow, depth: 0)

        return AppSnapshot(
            appName: app.localizedName ?? app.bundleIdentifier ?? "Unknown app",
            bundleIdentifier: app.bundleIdentifier,
            processIdentifier: app.processIdentifier,
            capturedAt: Date(),
            focusedWindow: windowSnapshot
        )
    }

    func focusedWindowElement(for app: NSRunningApplication) throws -> AXUIElement {
        guard AXIsProcessTrusted() else {
            throw AccessibilityReaderError.permissionDenied
        }

        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        return try focusedWindowElement(for: appElement)
    }

    func children(of element: AXUIElement) -> [AXUIElement] {
        guard let value = copyAttribute(element, kAXChildrenAttribute as CFString) else { return [] }
        return value as? [AXUIElement] ?? []
    }

    func stringAttribute(_ element: AXUIElement, _ attribute: CFString) -> String? {
        guard let value = copyAttribute(element, attribute) else { return nil }

        if let string = value as? String {
            let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }

        if CFGetTypeID(value) == CFNumberGetTypeID(), let number = value as? NSNumber {
            return number.stringValue
        }

        return nil
    }

    func frame(of element: AXUIElement) -> CGRect? {
        guard let position = pointAttribute(element, kAXPositionAttribute as CFString),
              let size = sizeAttribute(element, kAXSizeAttribute as CFString)
        else {
            return nil
        }

        return CGRect(origin: position, size: size)
    }

    private func focusedWindowElement(for appElement: AXUIElement) throws -> AXUIElement {
        if let value = copyAttribute(appElement, kAXFocusedWindowAttribute as CFString) {
            let window = value as! AXUIElement
            return window
        }

        if let value = copyAttribute(appElement, kAXWindowsAttribute as CFString),
           let windows = value as? [AXUIElement],
           let firstWindow = windows.first {
            return firstWindow
        }

        throw AccessibilityReaderError.missingWindow
    }

    private func snapshot(element: AXUIElement, depth: Int) -> UIElementSnapshot {
        let role = stringAttribute(element, kAXRoleAttribute as CFString) ?? "AXUnknown"
        let subrole = stringAttribute(element, kAXSubroleAttribute as CFString)
        let title = stringAttribute(element, kAXTitleAttribute as CFString)
        let value = stringAttribute(element, kAXValueAttribute as CFString)
        let description = stringAttribute(element, kAXDescriptionAttribute as CFString)
        let placeholder = stringAttribute(element, kAXPlaceholderValueAttribute as CFString)
        let identifier = stringAttribute(element, kAXIdentifierAttribute as CFString)
        let frame = frame(of: element)

        let childSnapshots: [UIElementSnapshot]
        if depth >= maxDepth {
            childSnapshots = []
        } else {
            childSnapshots = Array(children(of: element).prefix(maxChildrenPerElement))
                .map { snapshot(element: $0, depth: depth + 1) }
        }

        return UIElementSnapshot(
            role: role,
            subrole: subrole,
            title: title,
            value: value,
            description: description,
            placeholder: placeholder,
            identifier: identifier,
            frame: frame,
            children: childSnapshots
        )
    }

    private func copyAttribute(_ element: AXUIElement, _ attribute: CFString) -> CFTypeRef? {
        var value: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(element, attribute, &value)
        guard error == .success else { return nil }
        return value
    }

    private func pointAttribute(_ element: AXUIElement, _ attribute: CFString) -> CGPoint? {
        guard let value = copyAttribute(element, attribute),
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
        guard let value = copyAttribute(element, attribute),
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
}
