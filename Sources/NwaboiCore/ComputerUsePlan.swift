import Foundation

public struct ComputerUsePlan: Codable, Equatable, Sendable {
    public enum Status: String, Codable, Equatable, Sendable {
        case act
        case ask
        case done
        case refuse
    }

    public enum Risk: String, Codable, Equatable, Sendable {
        case low
        case medium
        case high
    }

    public let status: Status
    public let message: String?
    public let summary: String?
    public let risk: Risk
    public let actions: [ComputerUseAction]

    enum CodingKeys: String, CodingKey {
        case status
        case message
        case summary
        case risk
        case actions
    }

    public init(
        status: Status,
        message: String? = nil,
        summary: String? = nil,
        risk: Risk = .low,
        actions: [ComputerUseAction] = []
    ) {
        self.status = status
        self.message = message?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        self.summary = summary?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        self.risk = risk
        self.actions = actions
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.status = try container.decode(Status.self, forKey: .status)
        self.message = try container.decodeIfPresent(String.self, forKey: .message)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .nilIfEmpty
        self.summary = try container.decodeIfPresent(String.self, forKey: .summary)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .nilIfEmpty
        self.risk = try container.decodeIfPresent(Risk.self, forKey: .risk) ?? .low
        self.actions = try container.decodeIfPresent([ComputerUseAction].self, forKey: .actions) ?? []
    }
}

public struct ComputerUseAction: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Equatable, Sendable {
        case click
        case doubleClick = "double_click"
        case move
        case scroll
        case drag
        case typeText = "type"
        case keyPress = "keypress"
        case screenshot
        case wait
    }

    public let type: Kind
    public let x: Double?
    public let y: Double?
    public let button: String?
    public let text: String?
    public let keys: [String]
    public let deltaX: Double?
    public let deltaY: Double?
    public let durationMS: Int?
    public let path: [ComputerUsePoint]

    enum CodingKeys: String, CodingKey {
        case type
        case x
        case y
        case button
        case text
        case keys
        case deltaX = "delta_x"
        case deltaY = "delta_y"
        case scrollX
        case scrollY
        case scrollSnakeX = "scroll_x"
        case scrollSnakeY = "scroll_y"
        case durationMS = "duration_ms"
        case path
    }

    public init(
        type: Kind,
        x: Double? = nil,
        y: Double? = nil,
        button: String? = nil,
        text: String? = nil,
        keys: [String] = [],
        deltaX: Double? = nil,
        deltaY: Double? = nil,
        durationMS: Int? = nil,
        path: [ComputerUsePoint] = []
    ) {
        self.type = type
        self.x = x
        self.y = y
        self.button = button?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        self.text = text
        self.keys = keys
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.isEmpty == false }
        self.deltaX = deltaX
        self.deltaY = deltaY
        self.durationMS = durationMS
        self.path = path
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(Kind.self, forKey: .type)
        self.x = try container.decodeIfPresent(Double.self, forKey: .x)
        self.y = try container.decodeIfPresent(Double.self, forKey: .y)
        self.button = try container.decodeIfPresent(String.self, forKey: .button)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .nilIfEmpty
        self.text = try container.decodeIfPresent(String.self, forKey: .text)
        self.keys = (try container.decodeIfPresent([String].self, forKey: .keys) ?? [])
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.isEmpty == false }
        self.deltaX = try container.decodeIfPresent(Double.self, forKey: .deltaX)
            ?? container.decodeIfPresent(Double.self, forKey: .scrollX)
            ?? container.decodeIfPresent(Double.self, forKey: .scrollSnakeX)
        self.deltaY = try container.decodeIfPresent(Double.self, forKey: .deltaY)
            ?? container.decodeIfPresent(Double.self, forKey: .scrollY)
            ?? container.decodeIfPresent(Double.self, forKey: .scrollSnakeY)
        self.durationMS = try container.decodeIfPresent(Int.self, forKey: .durationMS)
        self.path = try container.decodeIfPresent([ComputerUsePoint].self, forKey: .path) ?? []
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encodeIfPresent(x, forKey: .x)
        try container.encodeIfPresent(y, forKey: .y)
        try container.encodeIfPresent(button, forKey: .button)
        try container.encodeIfPresent(text, forKey: .text)
        if keys.isEmpty == false {
            try container.encode(keys, forKey: .keys)
        }
        try container.encodeIfPresent(deltaX, forKey: .deltaX)
        try container.encodeIfPresent(deltaY, forKey: .deltaY)
        try container.encodeIfPresent(durationMS, forKey: .durationMS)
        if path.isEmpty == false {
            try container.encode(path, forKey: .path)
        }
    }

    public var textForTyping: String? {
        guard let text,
              text.isEmpty == false
        else {
            return nil
        }

        return text
    }

    public var scrollDeltaForExecution: (deltaX: Double, deltaY: Double)? {
        let deltaX = deltaX ?? 0
        let deltaY = deltaY ?? 0

        guard deltaX != 0 || deltaY != 0 else {
            return nil
        }

        return (deltaX, deltaY)
    }
}

public enum ComputerUseMouseButton: String, Equatable, Sendable {
    case left
    case right
    case middle

    public static func parse(_ rawValue: String?) -> ComputerUseMouseButton? {
        guard let rawValue else {
            return .left
        }

        switch rawValue.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "", "left", "primary", "button1", "button_1", "0", "1":
            return .left
        case "right", "secondary", "context", "contextmenu", "context_menu", "button2", "button_2", "2":
            return .right
        case "middle", "center", "auxiliary", "button3", "button_3", "wheel", "3":
            return .middle
        default:
            return nil
        }
    }
}

public struct ComputerUsePoint: Codable, Equatable, Sendable {
    public let x: Double
    public let y: Double

    enum CodingKeys: String, CodingKey {
        case x
        case y
    }

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    public init(from decoder: Decoder) throws {
        if var unkeyed = try? decoder.unkeyedContainer() {
            self.x = try unkeyed.decode(Double.self)
            self.y = try unkeyed.decode(Double.self)
            return
        }

        let keyed = try decoder.container(keyedBy: CodingKeys.self)
        self.x = try keyed.decode(Double.self, forKey: .x)
        self.y = try keyed.decode(Double.self, forKey: .y)
    }
}

public struct ComputerUseActionBatch: Equatable, Sendable {
    public let executableActions: [ComputerUseAction]
    public let requestedScreenshot: Bool
    public let skippedActionCount: Int

    public init(executableActions: [ComputerUseAction], requestedScreenshot: Bool, skippedActionCount: Int) {
        self.executableActions = executableActions
        self.requestedScreenshot = requestedScreenshot
        self.skippedActionCount = skippedActionCount
    }
}

public enum ComputerUseActionSequencer {
    public static func executablePrefixBeforeObservation(_ actions: [ComputerUseAction]) -> ComputerUseActionBatch {
        guard let screenshotIndex = actions.firstIndex(where: { $0.type == .screenshot }) else {
            return ComputerUseActionBatch(
                executableActions: actions,
                requestedScreenshot: false,
                skippedActionCount: 0
            )
        }

        return ComputerUseActionBatch(
            executableActions: Array(actions[..<screenshotIndex]),
            requestedScreenshot: true,
            skippedActionCount: actions.distance(from: actions.index(after: screenshotIndex), to: actions.endIndex)
        )
    }
}

public enum ComputerUsePlanParser {
    public enum Error: LocalizedError {
        case invalidJSON

        public var errorDescription: String? {
            "OpenAI returned an action plan Nwaboi could not read."
        }
    }

    public static func parse(_ text: String) throws -> ComputerUsePlan {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let jsonText: String
        if let start = trimmed.firstIndex(of: "{"),
           let end = trimmed.lastIndex(of: "}"),
           start <= end {
            jsonText = String(trimmed[start...end])
        } else {
            jsonText = trimmed
        }

        guard let data = jsonText.data(using: .utf8) else {
            throw Error.invalidJSON
        }

        do {
            return try JSONDecoder().decode(ComputerUsePlan.self, from: data)
        } catch {
            throw Error.invalidJSON
        }
    }
}

private extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
