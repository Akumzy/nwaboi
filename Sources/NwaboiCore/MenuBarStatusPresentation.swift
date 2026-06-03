import Foundation

public enum MenuBarCaptureState: Equatable, Sendable {
    case standby
    case idle
    case reading
    case failed
}

public enum MenuBarStatusTint: Equatable, Sendable {
    case secondary
    case accent
    case warning
}

public struct MenuBarStatusDescriptor: Equatable, Sendable {
    public let symbolName: String
    public let accessibilityDescription: String
    public let tint: MenuBarStatusTint
    public let tooltip: String

    public init(
        symbolName: String,
        accessibilityDescription: String,
        tint: MenuBarStatusTint,
        tooltip: String
    ) {
        self.symbolName = symbolName
        self.accessibilityDescription = accessibilityDescription
        self.tint = tint
        self.tooltip = tooltip
    }
}

public enum MenuBarStatusPresentation {
    public static func descriptor(
        state: MenuBarCaptureState,
        stateLabel: String,
        modeLabel: String,
        captureCount: Int,
        lastReadDescription: String?
    ) -> MenuBarStatusDescriptor {
        let symbolName: String
        let tint: MenuBarStatusTint

        switch state {
        case .standby:
            symbolName = "sparkles"
            tint = .secondary
        case .idle:
            symbolName = "sparkles"
            tint = .accent
        case .reading:
            symbolName = "eye"
            tint = .accent
        case .failed:
            symbolName = "exclamationmark.triangle"
            tint = .warning
        }

        var lines = [
            "Nwaboi: \(stateLabel)",
            modeLabel,
            "\(max(0, captureCount)) capture\(captureCount == 1 ? "" : "s")"
        ]

        lines.append(lastReadDescription ?? "No screen capture has run.")

        return MenuBarStatusDescriptor(
            symbolName: symbolName,
            accessibilityDescription: stateLabel,
            tint: tint,
            tooltip: lines.joined(separator: "\n")
        )
    }
}
