import Testing
@testable import NwaboiCore

@Test func computerUsePlanParserParsesActionPlan() throws {
    let plan = try ComputerUsePlanParser.parse("""
    {
      "status": "act",
      "summary": "Click and type",
      "risk": "low",
      "actions": [
        {"type": "click", "x": 100, "y": 200, "button": "left"},
        {"type": "type", "text": "Ada"}
      ]
    }
    """)

    #expect(plan.status == .act)
    #expect(plan.summary == "Click and type")
    #expect(plan.actions == [
        ComputerUseAction(type: .click, x: 100, y: 200, button: "left"),
        ComputerUseAction(type: .typeText, text: "Ada")
    ])
}

@Test func computerUsePlanParserParsesClarifyingQuestion() throws {
    let plan = try ComputerUsePlanParser.parse("""
    Model note:
    {"status":"ask","message":"Which account should I use?","risk":"low","actions":[]}
    """)

    #expect(plan.status == .ask)
    #expect(plan.message == "Which account should I use?")
    #expect(plan.actions.isEmpty)
}

@Test func computerUsePlanParserRejectsInvalidJSON() {
    #expect(throws: ComputerUsePlanParser.Error.invalidJSON) {
        _ = try ComputerUsePlanParser.parse("not json")
    }
}

@Test func computerUseActionTextForTypingPreservesWhitespace() throws {
    let plan = try ComputerUsePlanParser.parse("""
    {
      "status": "act",
      "actions": [
        {"type": "type", "text": "  Ada  "},
        {"type": "type", "text": "\\n"}
      ]
    }
    """)

    #expect(plan.actions[0].textForTyping == "  Ada  ")
    #expect(plan.actions[1].textForTyping == "\n")
    #expect(ComputerUseAction(type: .typeText, text: "   ").textForTyping == "   ")
    #expect(ComputerUseAction(type: .typeText, text: "").textForTyping == nil)
    #expect(ComputerUseAction(type: .typeText).textForTyping == nil)
}

@Test func computerUseActionScrollDeltaRequiresMovement() {
    #expect(ComputerUseAction(type: .scroll).scrollDeltaForExecution == nil)
    #expect(ComputerUseAction(type: .scroll, deltaX: 0, deltaY: 0).scrollDeltaForExecution == nil)

    let vertical = ComputerUseAction(type: .scroll, deltaY: -400).scrollDeltaForExecution
    #expect(vertical?.deltaX == 0)
    #expect(vertical?.deltaY == -400)

    let horizontal = ComputerUseAction(type: .scroll, deltaX: 120).scrollDeltaForExecution
    #expect(horizontal?.deltaX == 120)
    #expect(horizontal?.deltaY == 0)

    let tiny = ComputerUseAction(type: .scroll, deltaX: 0.25, deltaY: 0).scrollDeltaForExecution
    #expect(tiny?.deltaX == 0.25)
    #expect(tiny?.deltaY == 0)
}

@Test func computerUsePlanParserAcceptsSnakeCaseScrollDeltas() throws {
    let plan = try ComputerUsePlanParser.parse("""
    {
      "status": "act",
      "actions": [
        {"type": "scroll", "x": 100, "y": 200, "scroll_x": 12, "scroll_y": -240}
      ]
    }
    """)

    #expect(plan.actions == [
        ComputerUseAction(type: .scroll, x: 100, y: 200, deltaX: 12, deltaY: -240)
    ])
}

@Test func computerUseActionSequencerKeepsBatchWithoutScreenshot() {
    let actions = [
        ComputerUseAction(type: .click, x: 100, y: 200),
        ComputerUseAction(type: .typeText, text: "Ada")
    ]

    let batch = ComputerUseActionSequencer.executablePrefixBeforeObservation(actions)

    #expect(batch.executableActions == actions)
    #expect(batch.requestedScreenshot == false)
    #expect(batch.skippedActionCount == 0)
}

@Test func computerUseActionSequencerStopsAtScreenshotBoundary() {
    let actions = [
        ComputerUseAction(type: .click, x: 100, y: 200),
        ComputerUseAction(type: .screenshot),
        ComputerUseAction(type: .typeText, text: "Ada"),
        ComputerUseAction(type: .keyPress, keys: ["Return"])
    ]

    let batch = ComputerUseActionSequencer.executablePrefixBeforeObservation(actions)

    #expect(batch.executableActions == [
        ComputerUseAction(type: .click, x: 100, y: 200)
    ])
    #expect(batch.requestedScreenshot == true)
    #expect(batch.skippedActionCount == 2)
}

@Test func computerUseActionSequencerHandlesScreenshotFirst() {
    let actions = [
        ComputerUseAction(type: .screenshot),
        ComputerUseAction(type: .click, x: 100, y: 200)
    ]

    let batch = ComputerUseActionSequencer.executablePrefixBeforeObservation(actions)

    #expect(batch.executableActions.isEmpty)
    #expect(batch.requestedScreenshot == true)
    #expect(batch.skippedActionCount == 1)
}

@Test func computerUseMouseButtonParsesAliases() {
    #expect(ComputerUseMouseButton.parse(nil) == .left)
    #expect(ComputerUseMouseButton.parse("left") == .left)
    #expect(ComputerUseMouseButton.parse("primary") == .left)
    #expect(ComputerUseMouseButton.parse("right") == .right)
    #expect(ComputerUseMouseButton.parse("secondary") == .right)
    #expect(ComputerUseMouseButton.parse("context_menu") == .right)
    #expect(ComputerUseMouseButton.parse("middle") == .middle)
    #expect(ComputerUseMouseButton.parse("center") == .middle)
    #expect(ComputerUseMouseButton.parse("wheel") == .middle)
}

@Test func computerUseMouseButtonRejectsUnknownValues() {
    #expect(ComputerUseMouseButton.parse("side") == nil)
    #expect(ComputerUseMouseButton.parse("fourth") == nil)
}
