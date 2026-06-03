import Testing
@testable import NwaboiCore

@Test(arguments: [
    "drag the selected file into the folder",
    "resize the window so I can see the sidebar",
    "switch to the next tab",
    "copy the selected text",
    "paste it into the focused field",
    "close the dialog",
    "download the invoice",
    "upload this file",
    "zoom in",
    "turn on dark mode",
    "please move the cursor to the search box",
    "can you click the save button?",
    "I need you to open Calendar"
])
func computerUseIntentDetectorRoutesActionRequests(prompt: String) {
    #expect(ComputerUseIntentDetector.shouldUseComputerUse(for: prompt))
}

@Test(arguments: [
    "",
    "what is on this screen?",
    "read the screen",
    "summarize this page",
    "describe what you can see",
    "how many buttons are visible?",
    "is the Filters panel open?"
])
func computerUseIntentDetectorLeavesReadOnlyRequestsForScreenReasoning(prompt: String) {
    #expect(ComputerUseIntentDetector.shouldUseComputerUse(for: prompt) == false)
}

@Test func computerUseIntentDetectorRoutesReadThenActRequests() {
    #expect(ComputerUseIntentDetector.shouldUseComputerUse(for: "read this page and click the first result"))
}
