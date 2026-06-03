import CoreGraphics
import Foundation

struct AppSnapshot: Identifiable {
    let id = UUID()
    let appName: String
    let bundleIdentifier: String?
    let processIdentifier: pid_t
    let capturedAt: Date
    let focusedWindow: UIElementSnapshot?

    var flattenedElements: [UIElementSnapshot] {
        guard let focusedWindow else { return [] }
        return focusedWindow.flattened()
    }
}

struct UIElementSnapshot: Identifiable {
    let id = UUID()
    let role: String
    let subrole: String?
    let title: String?
    let value: String?
    let description: String?
    let placeholder: String?
    let identifier: String?
    let frame: CGRect?
    let children: [UIElementSnapshot]

    func flattened() -> [UIElementSnapshot] {
        [self] + children.flatMap { $0.flattened() }
    }

    var compactLabel: String {
        [title, placeholder, description, identifier]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { $0.isEmpty == false } ?? role
    }
}
