import Foundation
import Testing
@testable import NwaboiCore

@Test func nativeComputerUseParserParsesBatchedComputerCall() throws {
    let data = Data("""
    {
      "id": "resp_123",
      "output": [
        {
          "type": "computer_call",
          "call_id": "call_001",
          "actions": [
            {"type": "screenshot"},
            {"type": "click", "x": 42, "y": 80, "button": "left"},
            {"type": "type", "text": "Ada"}
          ],
          "pending_safety_checks": []
        }
      ]
    }
    """.utf8)

    let parsed = NativeComputerUseResponseParser.parse(data)

    #expect(parsed?.responseID == "resp_123")
    #expect(parsed?.calls.first?.callID == "call_001")
    #expect(parsed?.calls.first?.actions == [
        ComputerUseAction(type: .screenshot),
        ComputerUseAction(type: .click, x: 42, y: 80, button: "left"),
        ComputerUseAction(type: .typeText, text: "Ada")
    ])
}

@Test func nativeComputerUseParserParsesLegacySingleActionComputerCall() throws {
    let data = Data("""
    {
      "id": "resp_123",
      "output": [
        {
          "type": "computer_call",
          "call_id": "call_001",
          "action": {"type": "click", "x": 11, "y": 22, "button": "left"},
          "pending_safety_checks": []
        }
      ]
    }
    """.utf8)

    let parsed = NativeComputerUseResponseParser.parse(data)

    #expect(parsed?.calls.first?.actions == [
        ComputerUseAction(type: .click, x: 11, y: 22, button: "left")
    ])
}

@Test func nativeComputerUseParserParsesTextOnlyResponse() throws {
    let data = Data("""
    {
      "id": "resp_123",
      "output_text": "Done."
    }
    """.utf8)

    let parsed = NativeComputerUseResponseParser.parse(data)

    #expect(parsed?.responseID == "resp_123")
    #expect(parsed?.calls.isEmpty == true)
    #expect(parsed?.outputText == "Done.")
}

@Test func nativeComputerUseParserParsesScrollAndDragActions() throws {
    let data = Data("""
    {
      "id": "resp_123",
      "output": [
        {
          "type": "computer_call",
          "call_id": "call_001",
          "actions": [
            {"type": "scroll", "x": 100, "y": 200, "scrollX": 0, "scrollY": -400},
            {"type": "drag", "path": [[10, 20], {"x": 30, "y": 40}]}
          ]
        }
      ]
    }
    """.utf8)

    let parsed = NativeComputerUseResponseParser.parse(data)

    #expect(parsed?.calls.first?.actions == [
        ComputerUseAction(type: .scroll, x: 100, y: 200, deltaX: 0, deltaY: -400),
        ComputerUseAction(type: .drag, path: [
            ComputerUsePoint(x: 10, y: 20),
            ComputerUsePoint(x: 30, y: 40)
        ])
    ])
}

@Test func nativeComputerUseParserParsesPendingSafetyChecks() throws {
    let data = Data("""
    {
      "id": "resp_confirm",
      "output": [
        {
          "type": "computer_call",
          "call_id": "call_confirm",
          "actions": [],
          "pending_safety_checks": [
            {
              "id": "safety_1",
              "code": "user_confirmation",
              "message": "Please confirm before submitting."
            }
          ]
        }
      ]
    }
    """.utf8)

    let parsed = NativeComputerUseResponseParser.parse(data)

    #expect(parsed?.responseID == "resp_confirm")
    #expect(parsed?.calls.first?.callID == "call_confirm")
    #expect(parsed?.calls.first?.actions.isEmpty == true)
    #expect(parsed?.calls.first?.pendingSafetyChecks == [
        NativeComputerUseSafetyCheck(
            id: "safety_1",
            code: "user_confirmation",
            message: "Please confirm before submitting."
        )
    ])
}
