import Foundation

public struct NativeComputerUseResponse: Equatable, Sendable {
    public let responseID: String
    public let calls: [NativeComputerUseCall]
    public let outputText: String?

    public init(responseID: String, calls: [NativeComputerUseCall], outputText: String? = nil) {
        self.responseID = responseID
        self.calls = calls
        self.outputText = outputText?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
    }
}

public struct NativeComputerUseCall: Equatable, Sendable {
    public let callID: String
    public let actions: [ComputerUseAction]
    public let pendingSafetyChecks: [NativeComputerUseSafetyCheck]

    public init(
        callID: String,
        actions: [ComputerUseAction],
        pendingSafetyChecks: [NativeComputerUseSafetyCheck] = []
    ) {
        self.callID = callID
        self.actions = actions
        self.pendingSafetyChecks = pendingSafetyChecks
    }
}

public struct NativeComputerUseSafetyCheck: Codable, Equatable, Sendable {
    public let id: String
    public let code: String
    public let message: String

    public init(id: String, code: String, message: String) {
        self.id = id
        self.code = code
        self.message = message
    }
}

public enum NativeComputerUseResponseParser {
    public static func parse(_ data: Data) -> NativeComputerUseResponse? {
        guard let response = try? JSONDecoder().decode(Response.self, from: data),
              response.id.isEmpty == false
        else {
            return nil
        }

        let calls = (response.output ?? []).compactMap { item -> NativeComputerUseCall? in
            guard item.type == "computer_call",
                  let callID = item.callID?.trimmingCharacters(in: .whitespacesAndNewlines),
                  callID.isEmpty == false
            else {
                return nil
            }

            let actions = item.actions ?? item.action.map { [$0] } ?? []
            return NativeComputerUseCall(
                callID: callID,
                actions: actions,
                pendingSafetyChecks: item.pendingSafetyChecks ?? []
            )
        }

        return NativeComputerUseResponse(
            responseID: response.id,
            calls: calls,
            outputText: response.bestText
        )
    }
}

private struct Response: Decodable {
    let id: String
    let outputText: String?
    let output: [OutputItem]?

    enum CodingKeys: String, CodingKey {
        case id
        case outputText = "output_text"
        case output
    }

    var bestText: String? {
        if let outputText = outputText?.trimmingCharacters(in: .whitespacesAndNewlines),
           outputText.isEmpty == false {
            return outputText
        }

        return output?
            .flatMap { $0.content ?? [] }
            .compactMap(\.text)
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .nilIfEmpty
    }
}

private struct OutputItem: Decodable {
    let type: String?
    let callID: String?
    let action: ComputerUseAction?
    let actions: [ComputerUseAction]?
    let pendingSafetyChecks: [NativeComputerUseSafetyCheck]?
    let content: [OutputContent]?

    enum CodingKeys: String, CodingKey {
        case type
        case callID = "call_id"
        case action
        case actions
        case pendingSafetyChecks = "pending_safety_checks"
        case content
    }
}

private struct OutputContent: Decodable {
    let text: String?
}

private extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
