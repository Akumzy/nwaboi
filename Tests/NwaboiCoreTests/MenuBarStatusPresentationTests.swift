import Testing
@testable import NwaboiCore

@Test func menuBarPresentationShowsStandbyWhenNoCaptureHasRun() {
    let descriptor = MenuBarStatusPresentation.descriptor(
        state: .standby,
        stateLabel: "Not watching",
        modeLabel: "AI: local fallback",
        captureCount: 0,
        lastReadDescription: nil
    )

    #expect(descriptor.symbolName == "sparkles")
    #expect(descriptor.tint == .secondary)
    #expect(descriptor.accessibilityDescription == "Not watching")
    #expect(descriptor.tooltip.contains("Nwaboi: Not watching"))
    #expect(descriptor.tooltip.contains("0 captures"))
    #expect(descriptor.tooltip.contains("No screen capture has run."))
}

@Test func menuBarPresentationShowsReadingDuringCapture() {
    let descriptor = MenuBarStatusPresentation.descriptor(
        state: .reading,
        stateLabel: "Reading now",
        modeLabel: "AI: gpt-4.1-mini",
        captureCount: 1,
        lastReadDescription: "Last read 12:30 PM · 1280x720"
    )

    #expect(descriptor.symbolName == "eye")
    #expect(descriptor.tint == .accent)
    #expect(descriptor.tooltip.contains("Reading now"))
    #expect(descriptor.tooltip.contains("1 capture"))
}

@Test func menuBarPresentationShowsFailureWarning() {
    let descriptor = MenuBarStatusPresentation.descriptor(
        state: .failed,
        stateLabel: "Read failed",
        modeLabel: "AI: local fallback",
        captureCount: 2,
        lastReadDescription: "Last read 12:30 PM · 1280x720"
    )

    #expect(descriptor.symbolName == "exclamationmark.triangle")
    #expect(descriptor.tint == .warning)
    #expect(descriptor.tooltip.contains("2 captures"))
}
