import Foundation
import Testing
@testable import NwaboiCore

@Test func parserPrefersOutputText() throws {
    let data = Data("""
    {
      "output_text": "Direct answer",
      "output": [
        { "content": [ { "text": "Nested answer" } ] }
      ]
    }
    """.utf8)

    #expect(OpenAIResponseParser.bestText(from: data) == "Direct answer")
}

@Test func parserFallsBackToOutputContentParts() throws {
    let data = Data("""
    {
      "output": [
        { "content": [ { "text": "Line one" }, { "text": "Line two" } ] }
      ]
    }
    """.utf8)

    #expect(OpenAIResponseParser.bestText(from: data) == "Line one\nLine two")
}

@Test func parserExtractsErrorMessage() throws {
    let data = Data("""
    {
      "error": {
        "message": "Invalid API key"
      }
    }
    """.utf8)

    #expect(OpenAIResponseParser.errorMessage(from: data) == "Invalid API key")
}

@Test func parserRedactsAPIKeysFromErrorMessage() throws {
    let data = Data("""
    {
      "error": {
        "message": "Incorrect API key provided: sk-proj-********************************abcd. Create a new key."
      }
    }
    """.utf8)

    #expect(OpenAIResponseParser.errorMessage(from: data) == "Incorrect API key provided: [redacted-api-key]. Create a new key.")
}

@Test func parserReturnsNilForEmptyText() throws {
    let data = Data("""
    {
      "output_text": "   ",
      "output": []
    }
    """.utf8)

    #expect(OpenAIResponseParser.bestText(from: data) == nil)
}

@Test func streamingParserExtractsTextDelta() throws {
    let event = OpenAIResponseParser.streamingEvent(fromSSELine: """
    data: {"type":"response.output_text.delta","delta":"Hello","sequence_number":1}
    """)

    #expect(event == .textDelta("Hello"))
}

@Test func streamingParserExtractsFinalText() throws {
    let event = OpenAIResponseParser.streamingEvent(fromSSELine: """
    data: {"type":"response.output_text.done","text":"Hello world","sequence_number":2}
    """)

    #expect(event == .textDone("Hello world"))
}

@Test func streamingParserExtractsContentPartDoneText() throws {
    let event = OpenAIResponseParser.streamingEvent(fromSSELine: """
    data: {"type":"response.content_part.done","part":{"type":"output_text","text":"Final content part","annotations":[]},"sequence_number":3}
    """)

    #expect(event == .textDone("Final content part"))
}

@Test func streamingParserExtractsOutputItemDoneText() throws {
    let event = OpenAIResponseParser.streamingEvent(fromSSELine: """
    data: {"type":"response.output_item.done","item":{"type":"message","role":"assistant","content":[{"type":"output_text","text":"Final item text","annotations":[]}]},"sequence_number":4}
    """)

    #expect(event == .textDone("Final item text"))
}

@Test func streamingParserRedactsAPIKeysFromErrorEvents() throws {
    let event = OpenAIResponseParser.streamingEvent(fromSSELine: """
    data: {"type":"error","message":"Incorrect API key provided: sk-proj-********************************abcd."}
    """)

    #expect(event == .error("Incorrect API key provided: [redacted-api-key]."))
}

@Test func streamingParserIgnoresDoneSentinel() throws {
    #expect(OpenAIResponseParser.streamingEvent(fromSSELine: "data: [DONE]") == nil)
}
