import AppKit
import ApplicationServices
import CoreGraphics
import Foundation
import NwaboiCore

enum FormFillerError: LocalizedError {
    case permissionDenied
    case noWindow

    var errorDescription: String? {
        switch self {
        case .permissionDenied:
            return "Accessibility permission is not granted."
        case .noWindow:
            return "No readable form window was found."
        }
    }
}

final class FormFiller {
    private let accessibilityReader: AccessibilityReader
    private let actionExecutor: ActionExecutor

    init(accessibilityReader: AccessibilityReader, actionExecutor: ActionExecutor) {
        self.accessibilityReader = accessibilityReader
        self.actionExecutor = actionExecutor
    }

    func makeDraft(for app: NSRunningApplication, profile: UserProfile) throws -> FormFillDraft {
        guard AXIsProcessTrusted() else {
            throw FormFillerError.permissionDenied
        }

        let fields = try editableFields(for: app)

        var targets: [FormFillTarget] = []
        for field in fields {
            guard field.label.isEmpty == false else { continue }
            guard let value = profile.value(forLabel: field.label) else { continue }

            let item = FormFillItem(
                label: field.label,
                value: value,
                role: field.role,
                frame: field.frame
            )
            targets.append(FormFillTarget(item: item, element: field.element))
        }

        let plan = FormFillPlan(
            appName: app.localizedName ?? app.bundleIdentifier ?? "Unknown app",
            items: targets.map(\.item)
        )
        return FormFillDraft(plan: plan, targets: targets)
    }

    func makeDraft(for app: NSRunningApplication, values: [FillCommandValue]) throws -> FormFillDraft {
        guard AXIsProcessTrusted() else {
            throw FormFillerError.permissionDenied
        }

        let fields = try editableFields(for: app)
        var usedFieldIndexes = Set<Int>()
        var targets: [FormFillTarget] = []

        for value in values {
            guard value.label.isEmpty == false,
                  value.value.isEmpty == false,
                  FormFillPolicy.isSensitiveLabel(value.label) == false
            else {
                continue
            }

            guard let match = fields.enumerated().first(where: { index, field in
                usedFieldIndexes.contains(index) == false
                    && FormFillPolicy.labelsMatch(field.label, requestedLabel: value.label)
            }) else {
                continue
            }

            usedFieldIndexes.insert(match.offset)

            let item = FormFillItem(
                label: match.element.label,
                value: value.value,
                role: match.element.role,
                frame: match.element.frame
            )
            targets.append(FormFillTarget(item: item, element: match.element.element))
        }

        let plan = FormFillPlan(
            appName: app.localizedName ?? app.bundleIdentifier ?? "Unknown app",
            items: targets.map(\.item)
        )
        return FormFillDraft(plan: plan, targets: targets)
    }

    func apply(draft: FormFillDraft) -> FormFillResult {
        var applied = 0
        var skipped = 0

        for target in draft.targets {
            if actionExecutor.setValue(target.item.value, on: target.element) {
                applied += 1
            } else {
                skipped += 1
            }
        }

        return FormFillResult(appliedCount: applied, skippedCount: skipped)
    }

    private func collectEditableFields(from root: AXUIElement) -> [EditableField] {
        var result: [EditableField] = []
        collectEditableFields(from: root, into: &result, depth: 0)
        return result
    }

    private func editableFields(for app: NSRunningApplication) throws -> [EditableField] {
        let window = try accessibilityReader.focusedWindowElement(for: app)
        return collectEditableFields(from: window)
    }

    private func collectEditableFields(from element: AXUIElement, into result: inout [EditableField], depth: Int) {
        guard depth <= 9 else { return }

        let role = accessibilityReader.stringAttribute(element, kAXRoleAttribute as CFString) ?? ""
        if isEditableRole(role) {
            result.append(EditableField(
                element: element,
                role: role,
                label: label(for: element),
                frame: accessibilityReader.frame(of: element)
            ))
        }

        for child in accessibilityReader.children(of: element) {
            collectEditableFields(from: child, into: &result, depth: depth + 1)
        }
    }

    private func isEditableRole(_ role: String) -> Bool {
        role == (kAXTextFieldRole as String)
            || role == (kAXTextAreaRole as String)
            || role == (kAXComboBoxRole as String)
    }

    private func label(for element: AXUIElement) -> String {
        let candidates = [
            accessibilityReader.stringAttribute(element, kAXTitleAttribute as CFString),
            accessibilityReader.stringAttribute(element, kAXPlaceholderValueAttribute as CFString),
            accessibilityReader.stringAttribute(element, kAXDescriptionAttribute as CFString),
            accessibilityReader.stringAttribute(element, kAXHelpAttribute as CFString),
            accessibilityReader.stringAttribute(element, kAXIdentifierAttribute as CFString),
            accessibilityReader.stringAttribute(element, kAXValueDescriptionAttribute as CFString)
        ]

        return FormFillPolicy.firstUsableLabel(from: candidates) ?? ""
    }
}

private struct EditableField {
    let element: AXUIElement
    let role: String
    let label: String
    let frame: CGRect?
}

private extension UserProfile {
    func value(forLabel label: String) -> String? {
        FormFillPolicy.value(forLabel: label, fields: fields.map(\.coreField))
    }
}
