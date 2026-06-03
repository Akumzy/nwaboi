import Foundation

public enum OpenAIResponseParser {
    public static func bestText(from data: Data) -> String? {
        guard let decoded = try? JSONDecoder().decode(OpenAIResponse.self, from: data) else {
            return nil
        }

        return decoded.bestText
    }

    public static func errorMessage(from data: Data) -> String? {
        guard let message = (try? JSONDecoder().decode(OpenAIErrorMessage.self, from: data))?
            .error?
            .message?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .nilIfEmpty
        else {
            return nil
        }

        return sanitizedErrorMessage(message)
    }

    public static func streamingEvent(fromSSELine line: String) -> OpenAIStreamingEvent? {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("data:") else {
            return nil
        }

        let payload = trimmed.dropFirst("data:".count)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return streamingEvent(fromSSEData: payload)
    }

    public static func streamingEvent(fromSSEData payload: String) -> OpenAIStreamingEvent? {
        let trimmed = payload.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.isEmpty == false, trimmed != "[DONE]" else {
            return nil
        }

        guard let eventData = trimmed.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(OpenAIStreamingResponseEvent.self, from: eventData)
        else {
            return nil
        }

        switch decoded.type {
        case "response.output_text.delta":
            return decoded.delta.map(OpenAIStreamingEvent.textDelta)
        case "response.output_text.done":
            return decoded.text?
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .nilIfEmpty
                .map(OpenAIStreamingEvent.textDone)
        case "response.content_part.done":
            return decoded.part?.text?
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .nilIfEmpty
                .map(OpenAIStreamingEvent.textDone)
        case "response.output_item.done":
            return decoded.item?.bestText.map(OpenAIStreamingEvent.textDone)
        case "response.refusal.delta":
            return decoded.delta.map(OpenAIStreamingEvent.textDelta)
        case "response.refusal.done":
            return decoded.refusal?
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .nilIfEmpty
                .map(OpenAIStreamingEvent.textDone)
        case "response.completed":
            if let text = decoded.response?.bestText {
                return .textDone(text)
            }
            return .completed
        case "error", "response.failed", "response.incomplete":
            if let message = decoded.errorMessage {
                return .error(sanitizedErrorMessage(message))
            }
            return .error("OpenAI streaming request failed.")
        default:
            return nil
        }
    }

    private static func sanitizedErrorMessage(_ message: String) -> String {
        let pattern = #"\bsk-[A-Za-z0-9_\-\*]{8,}"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            return message
        }

        let range = NSRange(message.startIndex..<message.endIndex, in: message)
        return regex.stringByReplacingMatches(
            in: message,
            options: [],
            range: range,
            withTemplate: "[redacted-api-key]"
        )
    }
}

public enum OpenAIStreamingEvent: Equatable {
    case textDelta(String)
    case textDone(String)
    case completed
    case error(String)
}

private struct OpenAIResponse: Decodable {
    let outputText: String?
    let output: [OutputItem]?

    enum CodingKeys: String, CodingKey {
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
    let content: [OutputContent]?

    var bestText: String? {
        content?
            .compactMap(\.text)
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .nilIfEmpty
    }
}

private struct OutputContent: Decodable {
    let text: String?
}

private struct OpenAIErrorMessage: Decodable {
    let error: ErrorBody?

    struct ErrorBody: Decodable {
        let message: String?
    }
}

private struct OpenAIStreamingResponseEvent: Decodable {
    let type: String
    let delta: String?
    let text: String?
    let refusal: String?
    let message: String?
    let error: ErrorBody?
    let response: StreamingResponse?
    let item: OutputItem?
    let part: OutputContent?

    var errorMessage: String? {
        [
            error?.message,
            response?.error?.message,
            message
        ]
        .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty }
        .first
    }

    struct ErrorBody: Decodable {
        let message: String?
    }

    struct StreamingResponse: Decodable {
        let outputText: String?
        let output: [OutputItem]?
        let error: ErrorBody?

        enum CodingKeys: String, CodingKey {
            case outputText = "output_text"
            case output
            case error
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
}

private extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
