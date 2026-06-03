import AppKit
import CoreGraphics
import Foundation
import NwaboiCore

struct ComputerUsePlanningResult {
    let plan: ComputerUsePlan
    let capturedScreen: CapturedScreen?
    let appName: String?
}

struct NativeComputerUseRuntimeResult {
    let response: NativeComputerUseResponse
    let capturedScreen: CapturedScreen?
    let appName: String?
}

@MainActor
final class AgentRuntime {
    private let accessibilityReader: AccessibilityReader
    private let screenCaptureService: ScreenCaptureService
    private let openAIClient: OpenAIClient

    init(accessibilityReader: AccessibilityReader, screenCaptureService: ScreenCaptureService, openAIClient: OpenAIClient) {
        self.accessibilityReader = accessibilityReader
        self.screenCaptureService = screenCaptureService
        self.openAIClient = openAIClient
    }

    func summarizeCurrentScreen(
        for app: NSRunningApplication,
        prompt: String,
        conversationContext: String? = nil,
        onTextDelta: (@MainActor (String) -> Void)? = nil
    ) async throws -> AgentResult {
        let snapshot = try accessibilityReader.snapshot(for: app)
        let capturedScreen = try await capturedScreen()
        let localSummary = localSummary(snapshot: snapshot, capturedScreen: capturedScreen)

        guard openAIClient.isConfigured else {
            return AgentResult(
                text: """
                \(localSummary)

                This is a local fallback summary. Configure OpenAI to enable model-backed vision reasoning.
                """,
                provider: .localFallback,
                capturedScreen: capturedScreen
            )
        }

        do {
            let modelText: String
            if let onTextDelta {
                modelText = try await openAIClient.streamScreenSummary(
                    prompt: prompt,
                    accessibilitySummary: localSummary,
                    screen: capturedScreen,
                    conversationContext: conversationContext,
                    onTextDelta: onTextDelta
                )
            } else {
                modelText = try await openAIClient.summarizeScreen(
                    prompt: prompt,
                    accessibilitySummary: localSummary,
                    screen: capturedScreen,
                    conversationContext: conversationContext
                )
            }

            return AgentResult(
                text: modelText,
                provider: .openAI(model: openAIClient.model),
                capturedScreen: capturedScreen
            )
        } catch {
            return AgentResult(
                text: """
                OpenAI was configured, but the request failed: \(error.localizedDescription)

                \(localSummary)
                """,
                provider: .localFallback,
                capturedScreen: capturedScreen
            )
        }
    }

    func planScreenFill(
        for app: NSRunningApplication,
        prompt: String,
        conversationContext: String? = nil
    ) async throws -> ScreenFillSuggestion? {
        guard openAIClient.isConfigured else {
            return nil
        }

        let snapshot = try accessibilityReader.snapshot(for: app)
        let capturedScreen = try await capturedScreen()
        let localSummary = localSummary(snapshot: snapshot, capturedScreen: capturedScreen)
        return try await openAIClient.planScreenFill(
            prompt: prompt,
            accessibilitySummary: localSummary,
            screen: capturedScreen,
            conversationContext: conversationContext
        )
    }

    func planComputerUse(
        for app: NSRunningApplication,
        prompt: String,
        conversationContext: String? = nil,
        previousObservation: String?,
        iteration: Int
    ) async throws -> ComputerUsePlanningResult {
        let snapshot = try accessibilityReader.snapshot(for: app)
        let capturedScreen = try await capturedComputerScreen()
        let context = computerUseContext(snapshot: snapshot, capturedScreen: capturedScreen)
        let plan = try await openAIClient.planComputerUse(
            prompt: prompt,
            desktopContext: context,
            screen: capturedScreen,
            conversationContext: conversationContext,
            previousObservation: previousObservation,
            iteration: iteration
        )

        return ComputerUsePlanningResult(
            plan: plan,
            capturedScreen: capturedScreen,
            appName: app.localizedName ?? app.bundleIdentifier
        )
    }

    func startNativeComputerUse(
        for app: NSRunningApplication,
        prompt: String,
        conversationContext: String? = nil
    ) async throws -> NativeComputerUseRuntimeResult {
        let snapshot = try accessibilityReader.snapshot(for: app)
        let capturedScreen = try await capturedComputerScreen()
        let context = computerUseContext(snapshot: snapshot, capturedScreen: capturedScreen)
        let response = try await openAIClient.startNativeComputerUse(
            prompt: prompt,
            desktopContext: context,
            conversationContext: conversationContext
        )

        return NativeComputerUseRuntimeResult(
            response: response,
            capturedScreen: capturedScreen,
            appName: app.localizedName ?? app.bundleIdentifier
        )
    }

    func continueNativeComputerUse(
        for app: NSRunningApplication,
        previousResponseID: String,
        callID: String,
        acknowledgedSafetyChecks: [NativeComputerUseSafetyCheck] = []
    ) async throws -> NativeComputerUseRuntimeResult {
        let capturedScreen = try await screenCaptureService.captureComputerScreen()
        let response = try await openAIClient.continueNativeComputerUse(
            previousResponseID: previousResponseID,
            callID: callID,
            screen: capturedScreen,
            acknowledgedSafetyChecks: acknowledgedSafetyChecks
        )

        return NativeComputerUseRuntimeResult(
            response: response,
            capturedScreen: capturedScreen,
            appName: app.localizedName ?? app.bundleIdentifier
        )
    }

    private func localSummary(snapshot: AppSnapshot, capturedScreen: CapturedScreen?) -> String {
        let elements = snapshot.flattenedElements
        let controls = elements.filter { element in
            element.role.contains("Button")
                || element.role.contains("TextField")
                || element.role.contains("TextArea")
                || element.role.contains("ComboBox")
                || element.role.contains("CheckBox")
                || element.role.contains("PopUpButton")
        }

        let firstControls = controls.prefix(10).map { element in
            "- \(element.role): \(element.compactLabel)"
        }.joined(separator: "\n")

        let windowName = snapshot.focusedWindow?.compactLabel ?? "focused window"
        let screenLine = capturedScreen.map { "Captured screen: \($0.sizeLabel)." } ?? "Screen capture was not available."

        if firstControls.isEmpty {
            return """
            App: \(snapshot.appName)
            Window: \(windowName)
            \(screenLine)
            I did not find obvious controls in the accessibility tree.
            """
        }

        return """
        App: \(snapshot.appName)
        Window: \(windowName)
        \(screenLine)
        Visible controls:
        \(firstControls)
        """
    }

    private func computerUseContext(snapshot: AppSnapshot, capturedScreen: CapturedScreen?) -> String {
        let elements = snapshot.flattenedElements
        let controls = elements.filter { element in
            element.role.contains("Button")
                || element.role.contains("TextField")
                || element.role.contains("TextArea")
                || element.role.contains("ComboBox")
                || element.role.contains("CheckBox")
                || element.role.contains("PopUpButton")
                || element.role.contains("Menu")
                || element.role.contains("Link")
                || element.role.contains("StaticText")
        }

        let lines = controls.prefix(80).map { element -> String in
            let value = element.value?.trimmingCharacters(in: .whitespacesAndNewlines)
            let valuePart = value.map { $0.isEmpty ? "" : " value=\(Self.clipped($0))" } ?? ""
            return "- role=\(element.role) label=\(Self.clipped(element.compactLabel))\(valuePart) frame=\(Self.frameLabel(element.frame))"
        }.joined(separator: "\n")

        let windowName = snapshot.focusedWindow?.compactLabel ?? "focused window"
        let screenLine = capturedScreen.map { "Screenshot size: \($0.sizeLabel). Coordinates use screenshot/global screen pixels with origin at the top-left." } ?? "Screenshot unavailable."
        let controlsLine = lines.isEmpty ? "No useful accessibility controls were exposed." : lines

        return """
        Target app: \(snapshot.appName)
        Bundle: \(snapshot.bundleIdentifier ?? "unknown")
        Window: \(windowName)
        \(screenLine)
        Accessibility context:
        \(controlsLine)
        """
    }

    private static func frameLabel(_ frame: CGRect?) -> String {
        guard let frame else { return "unknown" }
        return "x:\(Int(frame.minX)) y:\(Int(frame.minY)) w:\(Int(frame.width)) h:\(Int(frame.height))"
    }

    private static func clipped(_ value: String, limit: Int = 120) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > limit else { return trimmed }
        return "\(trimmed.prefix(limit))..."
    }

    private func capturedScreen() async throws -> CapturedScreen? {
        do {
            return try await screenCaptureService.captureScreen()
        } catch ScreenCaptureServiceError.permissionDenied {
            return nil
        }
    }

    private func capturedComputerScreen() async throws -> CapturedScreen? {
        do {
            return try await screenCaptureService.captureComputerScreen()
        } catch ScreenCaptureServiceError.permissionDenied {
            return nil
        }
    }
}
