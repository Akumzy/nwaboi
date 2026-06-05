import AppKit
import ApplicationServices
import CoreGraphics
import NwaboiCore
import SwiftUI
import UniformTypeIdentifiers

private enum SupportUploadError: LocalizedError {
    case invalidResponse
    case requestFailed(String)

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "Support upload returned an invalid response."
        case .requestFailed(let message):
            return message
        }
    }
}

private struct TargetedTextFillDraft {
    let element: AXUIElement
    let value: String
    let fieldLabel: String
    let frame: CGRect?
}

private struct VisualTextFillDraft {
    let value: String
    let fieldLabel: String
    let frame: CGRect
}

private enum TextFillTarget {
    case accessibility(AXUIElement, CGRect?)
    case visual(CGRect)
}

private struct TextFillDraftItem {
    let value: String
    let fieldLabel: String
    let target: TextFillTarget
}

private struct RetryableTextFill {
    let item: TextFillDraftItem
    let appName: String?
}

private struct PendingNativeComputerUseConfirmation {
    let originalRequest: String
    let previousResponseID: String
    let callID: String
    let safetyChecks: [NativeComputerUseSafetyCheck]
    let targetProcessIdentifier: pid_t
    let targetAppName: String?
}

private struct PendingNativeComputerUseContinuation {
    let originalRequest: String
    let response: NativeComputerUseResponse
    let targetProcessIdentifier: pid_t
    let targetAppName: String?
}

private struct FieldCandidate {
    let element: AXUIElement
    let label: String
    let frame: CGRect?
    let score: Int
}

private struct VisualFieldCandidate {
    let label: String
    let frame: CGRect
    let score: Int
}

private enum VisibleValueKind {
    case email
    case phone
    case url
    case any

    var displayName: String {
        switch self {
        case .email:
            return "visible email"
        case .phone:
            return "visible phone"
        case .url:
            return "visible URL"
        case .any:
            return "visible value"
        }
    }

    func values(in text: String) -> [String] {
        switch self {
        case .email:
            return VisibleValueExtractor.emails(in: text)
        case .phone:
            return VisibleValueExtractor.phoneNumbers(in: text)
        case .url:
            return VisibleValueExtractor.urls(in: text)
        case .any:
            return text
                .split(whereSeparator: \.isNewline)
                .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { value in
                    value.count >= 2
                        && value.count <= 200
                        && FormFillPolicy.isGenericLabel(value) == false
                }
        }
    }
}

private enum ScreenGroundedValueSource {
    case explicit(String)
    case visible(kind: VisibleValueKind, ordinal: Int?)
    case rememberedNamed(String)
    case remembered
    case unknown
}

private struct ScreenGroundedFillIntent {
    let source: ScreenGroundedValueSource
    let targetLabel: String?
}

private struct VisibleTextSources {
    let accessibilityText: String
    let ocrResult: ScreenOCRResult?

    var screenText: String {
        ocrResult?.text ?? ""
    }

    var combinedText: String {
        [accessibilityText, screenText]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.isEmpty == false }
            .joined(separator: "\n")
    }

    func textForValues(kind: VisibleValueKind, requiredOrdinal: Int? = nil) -> String {
        let accessibilityCount = kind.values(in: accessibilityText).count
        let screenCount = kind.values(in: screenText).count

        if let requiredOrdinal {
            if screenCount >= requiredOrdinal {
                return screenText
            }
            if accessibilityCount >= requiredOrdinal {
                return accessibilityText
            }
        }

        if screenCount > accessibilityCount {
            return screenText
        }

        if accessibilityCount > 0 {
            return accessibilityText
        }

        return combinedText
    }
}

private struct RememberedVariableValues {
    var values: [String: String] = [:]
    var order: [String] = []

    var isEmpty: Bool {
        values.isEmpty
    }

    mutating func merge(_ newValues: [String: String]) {
        for (key, value) in newValues {
            if values[key] == nil {
                order.append(key)
            }
            values[key] = value
        }
    }

    func value(named key: String) -> String? {
        let normalizedKey = Self.normalized(key)
        return values.first { storedKey, _ in
            Self.normalized(storedKey) == normalizedKey
        }?.value
    }

    func firstMentioned(in text: String) -> (key: String, value: String)? {
        let normalizedText = Self.normalized(text)
        for key in order {
            let normalizedKey = Self.normalized(key)
            guard normalizedKey.isEmpty == false else { continue }
            if normalizedText.contains(normalizedKey),
               let value = values[key] {
                return (key, value)
            }
        }
        return nil
    }

    var summary: String? {
        guard isEmpty == false else { return nil }
        return order
            .compactMap { key in
                values[key].map { "\(key): \($0)" }
            }
            .joined(separator: "\n")
    }

    private static func normalized(_ value: String) -> String {
        value
            .lowercased()
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "-", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

@MainActor
private final class AssistantMessageStream {
    private weak var model: AppModel?
    private var messageID: UUID?
    private var text = ""

    init(model: AppModel) {
        self.model = model
    }

    func append(_ delta: String) {
        guard delta.isEmpty == false, let model else {
            return
        }

        text += delta

        if let messageID {
            model.replaceAssistant(id: messageID, text: text)
        } else {
            messageID = model.appendAssistant(text)
        }
    }

    func finish(with finalText: String) {
        guard let model else {
            return
        }

        if let messageID {
            model.replaceAssistant(id: messageID, text: finalText)
        } else {
            messageID = model.appendAssistant(finalText)
        }
    }
}

@MainActor
final class AppModel: ObservableObject {
    @Published var permissions = PermissionState(screenCaptureAllowed: false, accessibilityAllowed: false)
    @Published var targetApplicationName = "No target"
    @Published var prompt = ""
    @Published var messages: [ChatMessage] = []
    @Published var chatSessions: [ChatSession] = []
    @Published var activeChatSessionID: UUID?
    @Published var settingsPresentationRequest = 0
    @Published var isBusy = false
    @Published var formPlan: FormFillPlan?
    @Published var loadedPlugins: [PluginManifest] = []
    @Published var rejectedPlugins: [RejectedPluginManifest] = []
    @Published var captureStatus = CaptureStatus()
    @Published var auditEntries: [AuditLogEntry] = []
    @Published var settingsForm = AppSettingsForm()
    @Published var pendingActionPlan: ActionPlan?
    @Published var auditRetentionSummary = "Audit log retention: 30 days or 1,000 entries"
    @Published var sessionHealthSummary = "Session health: starting"
    @Published var approvedPluginIDs = Set<String>()
    @Published var aiConnectionStatus = "AI connection: not tested"
    @Published var isTestingAIConnection = false
    @Published var supportBundleStatus = "Support bundle: not exported"
    @Published var isUploadingSupportBundle = false
    @Published var pluginTrustMode: PluginTrustMode = ProcessInfo.processInfo.environment["NWABOI_REQUIRE_SIGNED_PLUGINS"] == "true" ? .requireVerifiedSignature : .localDevelopment
    @Published var trustedPluginPublishers: [TrustedPluginPublisher] = []

    private let permissionsManager = PermissionManager()
    private let activeApplicationTracker = ActiveApplicationTracker()
    private let accessibilityReader = AccessibilityReader()
    private let screenCaptureService = ScreenCaptureService()
    private let screenTextRecognizer = ScreenTextRecognizer()
    private let actionExecutor = ActionExecutor()
    private let pluginRegistry = PluginRegistry()
    private let pluginApprovalStore = PluginApprovalStore()
    private let trustedPluginPublisherStore = TrustedPluginPublisherStore()
    private let appStateStore = AppStateStore()
    private let auditLogStore = AuditLogStore()
    private let diagnosticsLogStore = DiagnosticsLogStore()
    private let sessionHealthStore = SessionHealthStore()
    private let supportBundleExporter = SupportBundleExporter()
    private let keychainStore = KeychainStore()
    private let profileStore = UserProfileStore()
    private let chatHistoryStore = ChatHistoryStore()
    private lazy var openAIClient = OpenAIClient(configuration: AppConfiguration.load())
    private lazy var formFiller = FormFiller(accessibilityReader: accessibilityReader, actionExecutor: actionExecutor)
    private lazy var agentRuntime = AgentRuntime(
        accessibilityReader: accessibilityReader,
        screenCaptureService: screenCaptureService,
        openAIClient: openAIClient
    )
    private var pendingFormFillDraft: FormFillDraft?
    private var pendingFocusedTextValue: String?
    private var pendingTargetedTextFill: TargetedTextFillDraft?
    private var pendingVisualTextFill: VisualTextFillDraft?
    private var pendingBatchTextFill: [TextFillDraftItem]?
    private var rememberedVisibleValue: String?
    private var rememberedTargetLabel: String?
    private var lastOCRResult: ScreenOCRResult?
    private var rememberedVariables = RememberedVariableValues()
    private var rememberedTaskIntent: String?
    private var retryableTextFill: RetryableTextFill?
    private var pendingComputerUsePrompt: String?
    private var pendingNativeComputerUseConfirmation: PendingNativeComputerUseConfirmation?
    private var pendingNativeComputerUseContinuation: PendingNativeComputerUseContinuation?

    init() {
        messages = Self.emptyChatMessages()
    }

    func bootstrap() async {
        beginSessionHealth()
        diagnostic(.info, subsystem: "app", event: "bootstrap.start", message: "Application bootstrap started")
        refreshPermissions()
        activeApplicationTracker.start()
        targetApplicationName = activeApplicationTracker.targetApplicationName
        loadTrustedPluginPublishers()
        loadPlugins()
        reloadPluginApprovals()
        captureStatus.intelligenceMode = openAIClient.isConfigured ? .openAI(model: openAIClient.model) : .localFallback
        loadPersistedAppState()
        loadChatHistory()
        reloadSettingsForm()
        pruneDiagnosticsLog()
        pruneAuditLog()
        reloadAuditLog()
        diagnostic(.info, subsystem: "app", event: "bootstrap.complete", message: "Application bootstrap completed", metadata: [
            "plugins": "\(loadedPlugins.count)",
            "approvedPlugins": "\(approvedPluginIDs.count)",
            "aiConfigured": openAIClient.isConfigured ? "true" : "false"
        ])
    }

    var activeChatTitle: String {
        activeChatSession?.menuTitle ?? "New chat"
    }

    var activeChatSession: ChatSession? {
        guard let activeChatSessionID else { return nil }
        return chatSessions.first { $0.id == activeChatSessionID }
    }

    private func loadPlugins() {
        let report = pluginRegistry.loadBundledReport()
        loadedPlugins = report.loaded
        rejectedPlugins = report.rejected

        for rejectedPlugin in rejectedPlugins {
            diagnostic(.warning, subsystem: "plugin", event: "manifest.rejected", message: rejectedPlugin.reason, metadata: [
                "manifest": rejectedPlugin.manifestPath
            ])
        }
    }

    private func loadTrustedPluginPublishers() {
        do {
            trustedPluginPublishers = try trustedPluginPublisherStore.loadPublishers()
            diagnostic(.info, subsystem: "plugin", event: "trusted_publishers.load", message: "Trusted plugin publishers loaded", metadata: [
                "publishers": "\(trustedPluginPublishers.count)"
            ])
        } catch {
            trustedPluginPublishers = []
            diagnostic(.warning, subsystem: "plugin", event: "trusted_publishers.load.failed", message: error.localizedDescription)
        }
    }

    func refreshPermissions() {
        permissions = permissionsManager.currentState()
        targetApplicationName = activeApplicationTracker.targetApplicationName
        diagnostic(.info, subsystem: "permissions", event: "refresh", message: "Permission state refreshed", metadata: [
            "screen": permissions.screenCaptureAllowed ? "granted" : "missing",
            "accessibility": permissions.accessibilityAllowed ? "granted" : "missing"
        ])
    }

    func requestAccessibilityPermission() {
        log(.permissionRequest, summary: "Requested Accessibility permission", appName: nil)
        _ = permissionsManager.requestAccessibilityPermission()
        refreshPermissions()
    }

    func requestScreenCapturePermission() {
        log(.permissionRequest, summary: "Requested Screen Recording permission", appName: nil)
        _ = permissionsManager.requestScreenCapturePermission()
        refreshPermissions()
    }

    func openAccessibilitySettings() {
        log(.permissionRequest, summary: "Opened Accessibility settings", appName: nil)
        permissionsManager.openAccessibilitySettings()
    }

    func openScreenCaptureSettings() {
        log(.permissionRequest, summary: "Opened Screen Recording settings", appName: nil)
        permissionsManager.openScreenCaptureSettings()
    }

    func openPrivacySettings() {
        log(.permissionRequest, summary: "Opened Privacy settings", appName: nil)
        permissionsManager.openPrivacySettings()
    }

    func repairStalePermissionsAndQuit() {
        log(.permissionRequest, summary: "Reset stale macOS permission grants", appName: nil)
        diagnostic(.warning, subsystem: "permissions", event: "repair_stale_grants", message: "Resetting Nwaboi TCC grants and quitting for a clean permission prompt")
        permissionsManager.resetPrivacyGrants()
        permissionsManager.openPrivacySettings()
        quit()
    }

    func readScreen() async {
        await runBusy {
            do {
                guard let target = activeApplicationTracker.targetApplication else {
                    diagnostic(.warning, subsystem: "capture", event: "no_target", message: "Read requested without target application")
                    appendAssistant("I do not have a target app yet. Switch to the app you want Nwaboi to read, then open this panel again.")
                    return
                }

                captureStatus.state = .capturing
                diagnostic(.info, subsystem: "capture", event: "read.start", message: "Screen read started", metadata: ["target": target.localizedName ?? target.bundleIdentifier ?? "unknown"])
                let stream = AssistantMessageStream(model: self)
                let result = try await agentRuntime.summarizeCurrentScreen(
                    for: target,
                    prompt: "Read the current screen and summarize what matters.",
                    conversationContext: conversationContextSummary(for: "Read the current screen and summarize what matters."),
                    onTextDelta: stream.append
                )
                record(result: result, appName: target.localizedName ?? target.bundleIdentifier)
                stream.finish(with: result.text)
            } catch {
                captureStatus.state = .failed(error.localizedDescription)
                diagnostic(.error, subsystem: "capture", event: "read.failed", message: error.localizedDescription)
                log(.error, summary: "Screen read failed: \(error.localizedDescription)", appName: activeApplicationTracker.targetApplicationName)
                appendAssistant("I could not read the current screen: \(error.localizedDescription)")
            }
        }
    }

    func sendPrompt() async {
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.isEmpty == false else { return }

        prompt = ""
        appendUser(trimmed)
        rememberContext(from: trimmed)

        await runBusy {
            if handlePendingActionResponse(trimmed) {
                return
            }

            if await handlePendingComputerUseFollowUp(trimmed) {
                return
            }

            clearPendingActionState()
            await handle(trimmed)
        }
    }

    private func handlePendingActionResponse(_ text: String) -> Bool {
        guard pendingActionPlan != nil else {
            return false
        }

        let normalized = text
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()

        if isAffirmativeActionText(normalized) {
            applyPendingActionPlan()
            return true
        }

        if ["no", "n", "cancel", "stop", "never mind", "nevermind"].contains(normalized)
            || normalized.hasPrefix("cancel ") {
            cancelFormFill()
            appendAssistant("Cancelled the pending action.")
            return true
        }

        return false
    }

    private func isAffirmativeActionText(_ normalized: String) -> Bool {
        ["yes", "y", "ok", "okay", "go ahead", "apply", "confirm", "do it", "run it", "proceed"].contains(normalized)
            || normalized.hasPrefix("yes ")
            || normalized.hasPrefix("yes,")
            || normalized.hasPrefix("go ahead")
            || normalized.hasPrefix("apply ")
    }

    private func isDirectComputerUseConfirmation(_ normalized: String) -> Bool {
        let compact = normalized
            .replacingOccurrences(of: ",", with: " ")
            .replacingOccurrences(of: ".", with: " ")
            .split(separator: " ")
            .joined(separator: " ")

        return [
            "yes", "y", "ok", "okay", "go ahead", "confirm", "confirmed",
            "continue", "proceed", "do it", "run it", "yes proceed",
            "yes continue", "yes go ahead"
        ].contains(compact)
    }

    private func clearPendingActionState() {
        formPlan = nil
        pendingActionPlan = nil
        pendingFormFillDraft = nil
        pendingFocusedTextValue = nil
        pendingTargetedTextFill = nil
        pendingVisualTextFill = nil
        pendingBatchTextFill = nil
    }

    func previewFormFill() {
        guard formFillerExtensionIsApproved() else {
            rejectUnapprovedFormFiller(action: "preview")
            return
        }

        guard let target = activeApplicationTracker.targetApplication else {
            diagnostic(.warning, subsystem: "form", event: "preview.no_target", message: "Form preview requested without target application")
            appendAssistant("Switch to the app with the form, then open Nwaboi again.")
            return
        }

        do {
            let profile = UserProfile(settings: profileStore.load())
            let draft = try formFiller.makeDraft(for: target, profile: profile)
            pendingFormFillDraft = draft
            formPlan = draft.plan
            pendingFocusedTextValue = nil
            pendingTargetedTextFill = nil
            pendingVisualTextFill = nil
            pendingBatchTextFill = nil

            if draft.plan.items.isEmpty {
                diagnostic(.info, subsystem: "form", event: "preview.empty", message: "Form fill preview produced no matches", metadata: ["target": draft.plan.appName])
                log(.formPreview, summary: "Prepared empty form fill preview", appName: draft.plan.appName, metadata: ["fields": "0"])
                appendAssistant("I found editable controls, but none matched your saved profile fields. Open settings and add profile values before applying fills.")
            } else {
                let actionPlan = ActionPlanFactory.formFillPlan(fieldCount: draft.plan.items.count, targetAppName: draft.plan.appName)
                pendingActionPlan = actionPlan
                diagnostic(.info, subsystem: "form", event: "preview.ready", message: "Form fill action plan created", metadata: ["fields": "\(draft.plan.items.count)"])
                log(.actionPlanCreated, summary: "Created form fill action plan", appName: draft.plan.appName, metadata: ["fields": "\(draft.plan.items.count)"])
                log(.formPreview, summary: "Prepared form fill preview", appName: draft.plan.appName, metadata: ["fields": "\(draft.plan.items.count)"])
                appendAssistant("I prepared \(draft.plan.items.count) field update\(draft.plan.items.count == 1 ? "" : "s"). Review the action plan before applying.")
            }
        } catch {
            diagnostic(.error, subsystem: "form", event: "preview.failed", message: error.localizedDescription)
            log(.error, summary: "Form preview failed: \(error.localizedDescription)", appName: activeApplicationTracker.targetApplicationName)
            appendAssistant("I could not prepare the form fill: \(error.localizedDescription)")
        }
    }

    func applyFormFill() {
        guard formFillerExtensionIsApproved() else {
            rejectUnapprovedFormFiller(action: "apply")
            formPlan = nil
            pendingFormFillDraft = nil
            pendingTargetedTextFill = nil
            pendingVisualTextFill = nil
            pendingBatchTextFill = nil
            pendingActionPlan = nil
            return
        }

        guard let draft = pendingFormFillDraft else {
            appendAssistant("There is no form fill plan to apply.")
            return
        }

        let result = formFiller.apply(draft: draft)
        formPlan = nil
        pendingFormFillDraft = nil
        pendingTargetedTextFill = nil
        pendingVisualTextFill = nil
            pendingBatchTextFill = nil
        pendingActionPlan = nil
        diagnostic(.info, subsystem: "form", event: "apply", message: "Form fill applied", metadata: [
            "applied": "\(result.appliedCount)",
            "skipped": "\(result.skippedCount)"
        ])
        log(.formApply, summary: "Applied form fill", appName: draft.plan.appName, metadata: [
            "applied": "\(result.appliedCount)",
            "skipped": "\(result.skippedCount)"
        ])
        appendAssistant("Applied \(result.appliedCount) field update\(result.appliedCount == 1 ? "" : "s"). Skipped \(result.skippedCount).")
    }

    func cancelFormFill() {
        if let plan = pendingActionPlan {
            diagnostic(.info, subsystem: "action", event: "cancel", message: "Action plan cancelled", metadata: ["kind": plan.kind.rawValue])
            log(.actionPlanCancelled, summary: "Cancelled action plan", appName: plan.targetAppName, metadata: ["kind": plan.kind.rawValue])
        }
        formPlan = nil
        pendingFormFillDraft = nil
        pendingFocusedTextValue = nil
        pendingTargetedTextFill = nil
        pendingVisualTextFill = nil
            pendingBatchTextFill = nil
        pendingActionPlan = nil
    }

    func startNewChat() {
        saveCurrentChatSession()
        clearPendingActionState()
        pendingComputerUsePrompt = nil
        pendingNativeComputerUseConfirmation = nil
        pendingNativeComputerUseContinuation = nil
        prompt = ""

        let session = ChatSession(title: "New chat", messages: Self.emptyChatMessages())
        activeChatSessionID = session.id
        messages = session.messages
        upsertChatSession(session)
        persistChatHistory()
    }

    func openChatSession(id: UUID) {
        saveCurrentChatSession()
        guard let session = chatSessions.first(where: { $0.id == id }) else {
            return
        }

        clearPendingActionState()
        pendingComputerUsePrompt = nil
        pendingNativeComputerUseConfirmation = nil
        pendingNativeComputerUseContinuation = nil
        prompt = ""
        activeChatSessionID = session.id
        messages = session.messages.isEmpty ? Self.emptyChatMessages() : session.messages
        UserDefaults.standard.set(session.id.uuidString, forKey: Self.activeChatSessionDefaultsKey)
    }

    func requestSettingsPresentation() {
        reloadSettingsForm()
        settingsPresentationRequest += 1
    }

    func quit() {
        saveCurrentChatSession()
        NSApp.terminate(nil)
    }

    func heartbeatSessionHealth() {
        do {
            try sessionHealthStore.heartbeat()
        } catch {
            diagnostic(.warning, subsystem: "app", event: "session.heartbeat.failed", message: error.localizedDescription)
        }
    }

    func endSessionHealth() {
        do {
            try sessionHealthStore.endSession()
            sessionHealthSummary = "Session health: clean shutdown recorded"
            diagnostic(.info, subsystem: "app", event: "session.clean_exit", message: "Clean shutdown recorded")
        } catch {
            diagnostic(.warning, subsystem: "app", event: "session.clean_exit.failed", message: error.localizedDescription)
        }
    }

    func approvePlugin(_ plugin: PluginManifest) {
        do {
            let trust = PluginTrustPolicy.assess(plugin, mode: pluginTrustMode, isBundled: true, trustedPublishers: trustedPluginPublishers)
            guard trust.isApprovable else {
                diagnostic(.warning, subsystem: "plugin", event: "approve.rejected_by_trust", message: trust.reviewDescription, metadata: [
                    "plugin": plugin.id,
                    "trust": trust.displayName
                ])
                appendAssistant("Extension approval blocked: \(trust.reviewDescription)")
                return
            }

            try pluginApprovalStore.approve(plugin)
            reloadPluginApprovals()
            diagnostic(.info, subsystem: "plugin", event: "approve", message: "Plugin approved", metadata: [
                "plugin": plugin.id,
                "version": plugin.version,
                "trust": trust.displayName
            ])
            log(.pluginApproval, summary: "Approved extension \(plugin.name)", appName: nil, metadata: [
                "plugin": plugin.id,
                "version": plugin.version,
                "trust": trust.displayName
            ])
        } catch {
            diagnostic(.error, subsystem: "plugin", event: "approve.failed", message: error.localizedDescription, metadata: ["plugin": plugin.id])
            appendAssistant("Extension approval failed: \(error.localizedDescription)")
        }
    }

    func revokePlugin(_ plugin: PluginManifest) {
        do {
            try pluginApprovalStore.revoke(pluginID: plugin.id)
            if plugin.id == PluginApprovalPolicy.formFillerPluginID {
                formPlan = nil
                pendingFormFillDraft = nil
                pendingTargetedTextFill = nil
                if pendingActionPlan?.kind == .formFill {
                    pendingActionPlan = nil
                }
            }
            reloadPluginApprovals()
            diagnostic(.info, subsystem: "plugin", event: "revoke", message: "Plugin approval revoked", metadata: [
                "plugin": plugin.id,
                "version": plugin.version
            ])
            log(.pluginApproval, summary: "Revoked extension \(plugin.name)", appName: nil, metadata: [
                "plugin": plugin.id,
                "version": plugin.version
            ])
        } catch {
            diagnostic(.error, subsystem: "plugin", event: "revoke.failed", message: error.localizedDescription, metadata: ["plugin": plugin.id])
            appendAssistant("Extension revoke failed: \(error.localizedDescription)")
        }
    }

    var formFillerIsApproved: Bool {
        formFillerExtensionIsApproved()
    }

    func reloadSettingsForm() {
        var form = AppSettingsForm()
        form.openAIAPIKey = (try? keychainStore.string(for: "openAIAPIKey")) ?? ""
        form.openAIModel = UserDefaults.standard.string(forKey: "openAIModel") ?? AppConfiguration.load().openAIModel
        form.openAIComputerModel = UserDefaults.standard.string(forKey: "openAIComputerModel") ?? "gpt-5.5"
        form.supportUploadEndpoint = UserDefaults.standard.string(forKey: "supportUploadEndpoint") ?? ""
        profileStore.load().applying(to: &form)
        settingsForm = form
    }

    func saveSettings() {
        do {
            let trimmedKey = settingsForm.openAIAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmedKey.isEmpty {
                try keychainStore.remove(account: "openAIAPIKey")
            } else {
                try keychainStore.setString(trimmedKey, for: "openAIAPIKey")
            }

            let model = settingsForm.openAIModel.trimmingCharacters(in: .whitespacesAndNewlines)
            UserDefaults.standard.set(model.isEmpty ? "gpt-4.1-mini" : model, forKey: "openAIModel")
            let computerModel = settingsForm.openAIComputerModel.trimmingCharacters(in: .whitespacesAndNewlines)
            UserDefaults.standard.set(computerModel.isEmpty ? "gpt-5.5" : computerModel, forKey: "openAIComputerModel")
            UserDefaults.standard.set(settingsForm.supportUploadEndpoint.trimmingCharacters(in: .whitespacesAndNewlines), forKey: "supportUploadEndpoint")
            try profileStore.save(UserProfileSettings(form: settingsForm))

            UserDefaults.standard.removeObject(forKey: "openAIConversationID")
            let configuration = AppConfiguration.load()
            openAIClient = OpenAIClient(configuration: configuration)
            agentRuntime = AgentRuntime(
                accessibilityReader: accessibilityReader,
                screenCaptureService: screenCaptureService,
                openAIClient: openAIClient
            )
            captureStatus.intelligenceMode = openAIClient.isConfigured ? .openAI(model: openAIClient.model) : .localFallback
            aiConnectionStatus = openAIClient.isConfigured ? "AI connection: saved, not tested" : "AI connection: local fallback"
            diagnostic(.info, subsystem: "settings", event: "save", message: "Settings saved", metadata: [
                "aiConfigured": openAIClient.isConfigured ? "true" : "false",
                "supportUploadConfigured": supportUploadEndpointURL() == nil ? "false" : "true",
                "profileFields": "\(settingsForm.configuredProfileFieldCount)"
            ])
            log(.settingsUpdate, summary: "Saved settings", appName: nil, metadata: [
                "aiConfigured": openAIClient.isConfigured ? "true" : "false",
                "supportUploadConfigured": supportUploadEndpointURL() == nil ? "false" : "true",
                "profileFields": "\(settingsForm.configuredProfileFieldCount)"
            ])
            appendAssistant("Settings saved.")
        } catch {
            diagnostic(.error, subsystem: "settings", event: "save.failed", message: error.localizedDescription)
            log(.error, summary: "Settings save failed: \(error.localizedDescription)", appName: nil)
            appendAssistant("Settings save failed: \(error.localizedDescription)")
        }
    }

    func testAIConnection() async {
        let trimmedKey = settingsForm.openAIAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let model = settingsForm.openAIModel.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmedKey.isEmpty == false else {
            aiConnectionStatus = "AI connection: missing API key"
            diagnostic(.warning, subsystem: "ai", event: "connection_test.missing_key", message: "AI connection test requested without an API key")
            return
        }

        isTestingAIConnection = true
        aiConnectionStatus = "AI connection: testing \(model.isEmpty ? "gpt-4.1-mini" : model)"
        defer { isTestingAIConnection = false }

        let testClient = OpenAIClient(configuration: AppConfiguration(
            openAIAPIKey: trimmedKey,
            openAIModel: model.isEmpty ? "gpt-4.1-mini" : model
        ))

        do {
            _ = try await testClient.testConnection()
            aiConnectionStatus = "AI connection: verified \(testClient.model)"
            diagnostic(.info, subsystem: "ai", event: "connection_test.success", message: "OpenAI connection test succeeded", metadata: [
                "model": testClient.model
            ])
            log(.aiConnectionTest, summary: "Verified OpenAI connection", appName: nil, provider: testClient.model)
        } catch {
            aiConnectionStatus = aiConnectionFailureStatus(for: error)
            diagnostic(.error, subsystem: "ai", event: "connection_test.failed", message: error.localizedDescription, metadata: [
                "model": testClient.model
            ])
            log(.aiConnectionTest, summary: "OpenAI connection test failed: \(error.localizedDescription)", appName: nil, provider: testClient.model)
        }
    }

    func clearAuditLog() {
        do {
            try auditLogStore.removeAll()
            auditEntries = []
            diagnostic(.info, subsystem: "privacy", event: "audit.clear", message: "Audit log cleared")
            appendAssistant("Audit log cleared.")
        } catch {
            diagnostic(.error, subsystem: "privacy", event: "audit.clear.failed", message: error.localizedDescription)
            appendAssistant("Audit log clear failed: \(error.localizedDescription)")
        }
    }

    func clearDiagnosticsLog() {
        do {
            try diagnosticsLogStore.removeAll()
            appendAssistant("Diagnostics log cleared.")
        } catch {
            appendAssistant("Diagnostics log clear failed: \(error.localizedDescription)")
        }
    }

    func exportSupportBundle() {
        do {
            let result = try supportBundleExporter.export()
            supportBundleStatus = "Support bundle: exported \(result.copiedFiles.count) files"
            diagnostic(.info, subsystem: "support", event: "bundle.exported", message: "Support bundle exported", metadata: [
                "files": "\(result.copiedFiles.count)",
                "path": result.bundleURL.path
            ])
            NSWorkspace.shared.activateFileViewerSelecting([result.bundleURL])
            appendAssistant("Support bundle exported to \(result.bundleURL.path).")
        } catch {
            supportBundleStatus = "Support bundle: export failed"
            diagnostic(.error, subsystem: "support", event: "bundle.export.failed", message: error.localizedDescription)
            appendAssistant("Support bundle export failed: \(error.localizedDescription)")
        }
    }

    func exportThread() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = "Nwaboi Thread \(Self.exportTimestamp()).md"
        panel.title = "Export Nwaboi Thread"
        panel.message = "Choose where to save this conversation transcript."

        guard panel.runModal() == .OK,
              let url = panel.url
        else {
            return
        }

        do {
            let transcript = threadMarkdown()
            try transcript.write(to: url, atomically: true, encoding: .utf8)
            diagnostic(.info, subsystem: "privacy", event: "thread.export", message: "Thread exported", metadata: [
                "messages": "\(messages.count)",
                "path": url.path
            ])
            NSWorkspace.shared.activateFileViewerSelecting([url])
            appendAssistant("Thread exported to \(url.path).")
        } catch {
            diagnostic(.error, subsystem: "privacy", event: "thread.export.failed", message: error.localizedDescription)
            appendAssistant("Thread export failed: \(error.localizedDescription)")
        }
    }

    private func threadMarkdown() -> String {
        var lines: [String] = [
            "# Nwaboi Thread",
            "",
            "Exported: \(Date().formatted(date: .complete, time: .complete))",
            "Target app: \(targetApplicationName)",
            ""
        ]

        for message in messages {
            let role = message.role == .user ? "User" : "Nwaboi"
            lines.append("## \(role)")
            lines.append("")
            lines.append(message.text)
            lines.append("")
        }

        return lines.joined(separator: "\n")
    }

    private static func exportTimestamp() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH-mm-ss"
        return formatter.string(from: Date())
    }

    func uploadSupportBundle() async {
        guard isUploadingSupportBundle == false else { return }
        guard let endpoint = supportUploadEndpointURL() else {
            supportBundleStatus = "Support bundle: upload endpoint not configured"
            appendAssistant("Add a support upload endpoint in Settings before uploading diagnostics.")
            return
        }

        isUploadingSupportBundle = true
        defer { isUploadingSupportBundle = false }

        do {
            let exported = try supportBundleExporter.export()
            let archive = try SupportBundleArchiver.archive(exported.bundleURL)
            let request = try SupportBundleUploadRequestBuilder.make(endpoint: endpoint, archiveURL: archive.archiveURL)
            let (data, response) = try await URLSession.shared.upload(for: request, fromFile: archive.archiveURL)

            guard let httpResponse = response as? HTTPURLResponse else {
                throw SupportUploadError.invalidResponse
            }

            guard (200..<300).contains(httpResponse.statusCode) else {
                let body = String(data: data, encoding: .utf8) ?? "HTTP \(httpResponse.statusCode)"
                throw SupportUploadError.requestFailed("HTTP \(httpResponse.statusCode): \(body.prefix(120))")
            }

            supportBundleStatus = "Support bundle: uploaded \(archive.archiveURL.lastPathComponent)"
            diagnostic(.info, subsystem: "support", event: "bundle.uploaded", message: "Support bundle uploaded", metadata: [
                "archive": archive.archiveURL.lastPathComponent,
                "endpointHost": endpoint.host ?? "unknown"
            ])
            appendAssistant("Support bundle uploaded to \(endpoint.host ?? "configured endpoint").")
        } catch {
            supportBundleStatus = "Support bundle: upload failed"
            diagnostic(.error, subsystem: "support", event: "bundle.upload.failed", message: error.localizedDescription)
            appendAssistant("Support bundle upload failed: \(error.localizedDescription)")
        }
    }

    func clearLocalData() {
        do {
            try auditLogStore.removeAll()
            try diagnosticsLogStore.removeAll()
            try appStateStore.removeAll()
            try sessionHealthStore.removeAll()
            try pluginApprovalStore.removeAll()
            try trustedPluginPublisherStore.removeAll()
            try profileStore.removeAll()
            try chatHistoryStore.removeAll()
            UserDefaults.standard.removeObject(forKey: "supportUploadEndpoint")
            UserDefaults.standard.removeObject(forKey: "openAIConversationID")
            UserDefaults.standard.removeObject(forKey: "openAIComputerModel")
            UserDefaults.standard.removeObject(forKey: Self.activeChatSessionDefaultsKey)
            openAIClient.resetConversation()

            auditEntries = []
            captureStatus = CaptureStatus(intelligenceMode: openAIClient.isConfigured ? .openAI(model: openAIClient.model) : .localFallback)
            settingsForm = AppSettingsForm()
            settingsForm.openAIAPIKey = (try? keychainStore.string(for: "openAIAPIKey")) ?? ""
            settingsForm.openAIModel = UserDefaults.standard.string(forKey: "openAIModel") ?? AppConfiguration.load().openAIModel
            settingsForm.openAIComputerModel = UserDefaults.standard.string(forKey: "openAIComputerModel") ?? "gpt-5.5"
            formPlan = nil
            pendingFormFillDraft = nil
            pendingFocusedTextValue = nil
            pendingTargetedTextFill = nil
            pendingVisualTextFill = nil
            pendingBatchTextFill = nil
            rememberedVisibleValue = nil
            rememberedTargetLabel = nil
            lastOCRResult = nil
            rememberedVariables = RememberedVariableValues()
            rememberedTaskIntent = nil
            pendingComputerUsePrompt = nil
            pendingNativeComputerUseConfirmation = nil
            pendingNativeComputerUseContinuation = nil
            pendingActionPlan = nil
            let session = ChatSession(title: "New chat", messages: Self.emptyChatMessages())
            activeChatSessionID = session.id
            chatSessions = [session]
            messages = session.messages
            approvedPluginIDs = []
            trustedPluginPublishers = []
            sessionHealthSummary = "Session health: reset"
            aiConnectionStatus = openAIClient.isConfigured ? "AI connection: saved, not tested" : "AI connection: local fallback"
            appendAssistant("Local app data cleared. API key and macOS permissions were not changed.")
        } catch {
            appendAssistant("Local data clear failed: \(error.localizedDescription)")
        }
    }

    private func handle(_ text: String) async {
        let lowercased = text.lowercased()

        if isRetryText(lowercased) {
            retryLastTextFill()
            return
        }

        if shouldUseComputerForScreenQuestion(lowercased) {
            await runComputerUseTask(requestText: text)
            return
        }

        if shouldUseComputerUse(for: lowercased) {
            await runComputerUseTask(requestText: text)
            return
        }

        if let fillCommand = FillCommandParser.parse(text) {
            await handle(fillCommand)
            return
        }

        if isAffirmativeActionText(lowercased),
           rememberedVariables.isEmpty == false {
            await createRememberedBatchFillPlan()
            return
        }

        if lowercased.contains("read") || lowercased.contains("screen") || lowercased.contains("what") {
            await askAboutCurrentScreen(trimmedPrompt: text)
            return
        }

        await askAboutCurrentScreen(trimmedPrompt: text)
    }

    private func shouldUseComputerUse(for lowercased: String) -> Bool {
        ComputerUseIntentDetector.shouldUseComputerUse(for: lowercased)
    }

    private func handlePendingComputerUseFollowUp(_ text: String) async -> Bool {
        guard pendingComputerUsePrompt != nil
            || pendingNativeComputerUseConfirmation != nil
            || pendingNativeComputerUseContinuation != nil
        else {
            return false
        }

        let normalized = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if ["cancel", "stop", "never mind", "nevermind", "no"].contains(normalized) {
            pendingComputerUsePrompt = nil
            pendingNativeComputerUseConfirmation = nil
            pendingNativeComputerUseContinuation = nil
            appendAssistant("Cancelled the pending computer-use task.")
            return true
        }

        if let pendingNative = pendingNativeComputerUseConfirmation,
           isDirectComputerUseConfirmation(normalized) {
            pendingComputerUsePrompt = nil
            pendingNativeComputerUseConfirmation = nil
            pendingNativeComputerUseContinuation = nil
            await continueConfirmedNativeComputerUse(pendingNative)
            return true
        }

        if let pendingNative = pendingNativeComputerUseContinuation,
           isDirectComputerUseConfirmation(normalized) {
            pendingComputerUsePrompt = nil
            pendingNativeComputerUseConfirmation = nil
            pendingNativeComputerUseContinuation = nil
            await continuePendingNativeComputerUse(pendingNative)
            return true
        }

        let pending = pendingNativeComputerUseConfirmation?.originalRequest
            ?? pendingNativeComputerUseContinuation?.originalRequest
            ?? pendingComputerUsePrompt
            ?? text
        pendingComputerUsePrompt = nil
        pendingNativeComputerUseConfirmation = nil
        pendingNativeComputerUseContinuation = nil
        await runComputerUseTask(requestText: """
        Original task:
        \(pending)

        User follow-up:
        \(text)
        """)
        return true
    }

    private func isRetryText(_ normalized: String) -> Bool {
        let text = normalized.trimmingCharacters(in: .whitespacesAndNewlines)
        return text == "try again"
            || text == "retry"
            || text == "again"
            || text == "run again"
            || text == "do it again"
            || text == "attempt again"
    }

    private func shouldUseComputerForScreenQuestion(_ lowercased: String) -> Bool {
        guard openAIClient.isConfigured else {
            return false
        }

        let text = lowercased.trimmingCharacters(in: .whitespacesAndNewlines)
        let isQuestion = text.hasPrefix("what ")
            || text.hasPrefix("who ")
            || text.hasPrefix("which ")
            || text.hasPrefix("where ")
            || text.hasPrefix("show ")
            || text.hasPrefix("read ")

        guard isQuestion else {
            return false
        }

        return text.contains(" row")
            || text.contains(" table")
            || text.contains(" form")
            || text.contains(" field")
            || text.contains(" on this page")
            || text.contains(" on the page")
            || text.contains(" current page")
            || text.contains("full name")
            || text.contains("visible")
    }

    private func handle(_ command: FillCommand) async {
        switch command {
        case .preset:
            previewFormFill()
        case .focused(let value):
            createFocusedTextPlan(value: value)
        case .targeted(let values):
            previewPromptFormFill(values: values)
        case .screenGrounded(let requestText):
            await createScreenGroundedFillPlan(requestText: requestText)
        case .missingDetails:
            appendAssistant("Tell me what to fill and where. For example: `fill \"hello\" into the visible field label` or `fill focused field with hello`.")
        }
    }

    private func previewPromptFormFill(values: [FillCommandValue]) {
        guard formFillerExtensionIsApproved() else {
            rejectUnapprovedFormFiller(action: "prompt-fill")
            return
        }

        guard let target = activeApplicationTracker.targetApplication else {
            diagnostic(.warning, subsystem: "form", event: "prompt_fill.no_target", message: "Prompt form fill requested without target application")
            appendAssistant("Switch to the app with the form, then open Nwaboi again.")
            return
        }

        do {
            let draft = try formFiller.makeDraft(for: target, values: values)
            pendingFormFillDraft = draft
            formPlan = draft.plan
            pendingFocusedTextValue = nil
            pendingTargetedTextFill = nil
            pendingVisualTextFill = nil
            pendingBatchTextFill = nil

            if draft.plan.items.isEmpty {
                let requestedLabels = values.map(\.label).joined(separator: ", ")
                diagnostic(.info, subsystem: "form", event: "prompt_fill.empty", message: "Prompt form fill produced no matches", metadata: [
                    "target": draft.plan.appName,
                    "requestedLabels": requestedLabels
                ])
                log(.formPreview, summary: "Prepared empty prompt form fill preview", appName: draft.plan.appName, metadata: [
                    "fields": "0"
                ])
                appendAssistant("I understood the fill request, but could not match those fields in the current app. Try focusing the target field and saying `fill focused field with ...`, or use a form with accessible field labels.")
            } else {
                let actionPlan = ActionPlanFactory.formFillPlan(fieldCount: draft.plan.items.count, targetAppName: draft.plan.appName)
                pendingActionPlan = actionPlan
                diagnostic(.info, subsystem: "form", event: "prompt_fill.ready", message: "Prompt form fill action plan created", metadata: [
                    "fields": "\(draft.plan.items.count)"
                ])
                log(.actionPlanCreated, summary: "Created prompt form fill action plan", appName: draft.plan.appName, metadata: [
                    "fields": "\(draft.plan.items.count)"
                ])
                log(.formPreview, summary: "Prepared prompt form fill preview", appName: draft.plan.appName, metadata: [
                    "fields": "\(draft.plan.items.count)"
                ])
                appendAssistant("I prepared \(draft.plan.items.count) requested field update\(draft.plan.items.count == 1 ? "" : "s"). Review the action plan before applying.")
            }
        } catch {
            diagnostic(.error, subsystem: "form", event: "prompt_fill.failed", message: error.localizedDescription)
            log(.error, summary: "Prompt form fill failed: \(error.localizedDescription)", appName: activeApplicationTracker.targetApplicationName)
            appendAssistant("I could not prepare the requested fill: \(error.localizedDescription)")
        }
    }

    private func askAboutCurrentScreen(trimmedPrompt: String) async {
        do {
            guard let target = activeApplicationTracker.targetApplication else {
                diagnostic(.warning, subsystem: "capture", event: "question.no_target", message: "Screen question requested without target application")
                appendAssistant("I do not have a target app yet. Switch to the app you want Nwaboi to read, then open this panel again.")
                return
            }

            captureStatus.state = .capturing
            diagnostic(.info, subsystem: "capture", event: "question.start", message: "Screen question started", metadata: ["target": target.localizedName ?? target.bundleIdentifier ?? "unknown"])
            let stream = AssistantMessageStream(model: self)
            let result = try await agentRuntime.summarizeCurrentScreen(
                for: target,
                prompt: trimmedPrompt,
                conversationContext: conversationContextSummary(for: trimmedPrompt),
                onTextDelta: stream.append
            )
            record(result: result, appName: target.localizedName ?? target.bundleIdentifier)
            stream.finish(with: result.text)
        } catch {
            captureStatus.state = .failed(error.localizedDescription)
            diagnostic(.error, subsystem: "capture", event: "question.failed", message: error.localizedDescription)
            log(.error, summary: "Screen question failed: \(error.localizedDescription)", appName: activeApplicationTracker.targetApplicationName)
            appendAssistant("I could not answer from the current screen: \(error.localizedDescription)")
        }
    }

    func applyPendingActionPlan() {
        guard let plan = pendingActionPlan else {
            appendAssistant("There is no action plan to apply.")
            return
        }

        switch plan.kind {
        case .textFill:
            if pendingBatchTextFill != nil {
                applyBatchTextPlan(plan)
            } else if pendingVisualTextFill != nil {
                applyVisualTextPlan(plan)
            } else if pendingTargetedTextFill != nil {
                applyTargetedTextPlan(plan)
            } else {
                applyFocusedTextPlan(plan)
            }
        case .formFill:
            applyFormFill()
        }
    }

    private func createFocusedTextPlan(value: String) {
        guard let plan = ActionPlanFactory.textFillPlan(value: value, targetAppName: activeApplicationTracker.targetApplicationName) else {
            appendAssistant("Tell me the value to place in the focused field.")
            return
        }

        formPlan = nil
        pendingFormFillDraft = nil
        pendingTargetedTextFill = nil
        pendingVisualTextFill = nil
            pendingBatchTextFill = nil
        pendingFocusedTextValue = value
        pendingActionPlan = plan
        diagnostic(.info, subsystem: "action", event: "text_fill.plan", message: "Focused text fill action plan created", metadata: ["steps": "\(plan.steps.count)"])
        log(.actionPlanCreated, summary: "Created focused text fill action plan", appName: plan.targetAppName, metadata: [
            "kind": plan.kind.rawValue,
            "steps": "\(plan.steps.count)"
        ])
        appendAssistant("I prepared a focused-field fill. Review the action plan before applying.")
    }

    private func actionTargetApplication() -> NSRunningApplication? {
        activeApplicationTracker.targetApplication
    }

    private func recordTextFillExecution(
        _ result: TextFillExecutionResult,
        event: String,
        field: String,
        appName: String?,
        extraMetadata: [String: String] = [:]
    ) {
        var metadata = extraMetadata
        metadata["field"] = field
        metadata["method"] = result.method
        metadata["attempts"] = result.attempts.joined(separator: " -> ")
        metadata["verified"] = result.verified ? "true" : "false"
        if let observedValue = result.observedValue {
            metadata["observedCharacters"] = "\(observedValue.count)"
        }
        if let failureReason = result.failureReason {
            metadata["failureReason"] = failureReason
        }

        switch result.status {
        case .verified:
            diagnostic(.info, subsystem: "action", event: event, message: "Text fill verified", metadata: metadata)
            log(.textFill, summary: "Verified text fill", appName: appName, metadata: metadata)
        case .attemptedUnverified:
            diagnostic(.warning, subsystem: "action", event: event, message: "Text fill attempted but unverified", metadata: metadata)
            log(.textFill, summary: "Attempted unverified text fill", appName: appName, metadata: metadata)
        case .failed:
            diagnostic(.warning, subsystem: "action", event: event, message: "Text fill failed", metadata: metadata)
            log(.error, summary: "Text fill failed", appName: appName, metadata: metadata)
        }
    }

    private func appendTextFillExecutionMessage(
        _ result: TextFillExecutionResult,
        verifiedMessage: String,
        unverifiedMessage: String,
        failedMessage: String
    ) {
        switch result.status {
        case .verified:
            appendAssistant(verifiedMessage)
        case .attemptedUnverified:
            appendAssistant("\(unverifiedMessage) Method: \(result.method). \(result.failureReason ?? "No verification detail was available.")")
        case .failed:
            appendAssistant("\(failedMessage) Method: \(result.method). \(result.failureReason ?? "No failure detail was available.")")
        }
    }

    private func applyFocusedTextPlan(_ plan: ActionPlan) {
        guard let value = pendingFocusedTextValue else {
            appendAssistant("The text fill plan is missing its value.")
            pendingActionPlan = nil
            return
        }

        let result = actionExecutor.replaceFocusedText(value, targetApp: actionTargetApplication())
        recordTextFillExecution(result, event: "text_fill.apply", field: "Focused field", appName: plan.targetAppName)
        appendTextFillExecutionMessage(
            result,
            verifiedMessage: "Filled the focused field and confirmed the value.",
            unverifiedMessage: "I attempted to fill the focused field, but could not confirm that the target app accepted the value.",
            failedMessage: "I could not fill the focused field."
        )

        pendingFocusedTextValue = nil
        pendingActionPlan = nil
    }

    private func runComputerUseTask(requestText: String) async {
        guard openAIClient.isConfigured else {
            appendAssistant("General computer control needs OpenAI configured. Add an API key and a vision-capable model in Settings, then ask again.")
            return
        }

        guard let target = activeApplicationTracker.targetApplication else {
            diagnostic(.warning, subsystem: "computer", event: "task.no_target", message: "Computer-use task requested without target application")
            appendAssistant("Switch to the app you want me to control, then ask again.")
            return
        }

        if await runNativeComputerUseTask(requestText: requestText, target: target) {
            return
        }

        let maxTurns = 8
        var previousObservation: String?
        var executedActionCount = 0
        var announcedPlan = false

        for iteration in 1...maxTurns {
            do {
                let result = try await agentRuntime.planComputerUse(
                    for: target,
                    prompt: requestText,
                    conversationContext: conversationContextSummary(for: requestText),
                    previousObservation: previousObservation,
                    iteration: iteration
                )
                record(
                    result: AgentResult(
                        text: result.plan.summary ?? result.plan.message ?? result.plan.status.rawValue,
                        provider: .openAI(model: openAIClient.model),
                        capturedScreen: result.capturedScreen
                    ),
                    appName: result.appName
                )

                switch result.plan.status {
                case .ask:
                    pendingComputerUsePrompt = requestText
                    pendingNativeComputerUseContinuation = nil
                    appendAssistant(result.plan.message ?? "I need one clarification before I can do that.")
                    return
                case .done:
                    appendAssistant(result.plan.message ?? (executedActionCount > 0 ? "Done." : "That already appears to be done."))
                    return
                case .refuse:
                    appendAssistant(result.plan.message ?? "I cannot safely do that.")
                    return
                case .act:
                    guard result.plan.actions.isEmpty == false else {
                        appendAssistant("The AI planner decided to act but did not return any executable steps.")
                        return
                    }

                    if result.plan.risk == .high {
                        pendingComputerUsePrompt = requestText
                        pendingNativeComputerUseContinuation = nil
                        let summary = result.plan.summary ?? "This action may be high risk."
                        appendAssistant("\(summary) Confirm before I continue.")
                        return
                    }

                    let actionBatch = ComputerUseActionSequencer.executablePrefixBeforeObservation(result.plan.actions)

                    if announcedPlan == false {
                        let summary = result.plan.summary ?? "I found the next UI steps."
                        let actionDescription = actionBatch.executableActions.isEmpty
                            ? "Capturing the screen"
                            : "Executing \(actionBatch.executableActions.count) step\(actionBatch.executableActions.count == 1 ? "" : "s")"
                        appendAssistant("Plan: \(summary) \(actionDescription), then checking the screen.")
                        announcedPlan = true
                    }

                    if actionBatch.skippedActionCount > 0 {
                        diagnostic(.warning, subsystem: "computer", event: "actions.skipped_after_screenshot", message: "Skipped actions after screenshot boundary", metadata: [
                            "iteration": "\(iteration)",
                            "skipped": "\(actionBatch.skippedActionCount)",
                            "target": result.appName ?? "unknown"
                        ])
                    }

                    let executions = actionBatch.executableActions.isEmpty
                        ? []
                        : actionExecutor.executeComputerUseActions(actionBatch.executableActions, targetApp: target)
                    executedActionCount += executions.count
                    previousObservation = executions.map(\.summary).joined(separator: "; ")
                    if actionBatch.requestedScreenshot {
                        previousObservation = [previousObservation ?? "", "screenshot requested"]
                            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                            .filter { $0.isEmpty == false }
                            .joined(separator: "; ")
                    }
                    let failed = executions.filter { $0.succeeded == false }

                    diagnostic(.info, subsystem: "computer", event: "actions.executed", message: "Computer-use actions executed", metadata: [
                        "iteration": "\(iteration)",
                        "actions": "\(executions.count)",
                        "failed": "\(failed.count)",
                        "model_actions": "\(result.plan.actions.count)",
                        "screenshot_requested": "\(actionBatch.requestedScreenshot)",
                        "target": result.appName ?? "unknown"
                    ])
                    log(.textFill, summary: "Executed computer-use action batch", appName: result.appName, metadata: [
                        "actions": "\(executions.count)",
                        "failed": "\(failed.count)",
                        "screenshot_requested": "\(actionBatch.requestedScreenshot)"
                    ])

                    if executions.isEmpty == false, failed.count == executions.count {
                        appendAssistant("I tried the planned actions, but none could be executed: \(failed.map(\.summary).joined(separator: "; ")).")
                        return
                    }

                    try? await Task.sleep(nanoseconds: actionBatch.requestedScreenshot ? 250_000_000 : 650_000_000)
                }
            } catch {
                diagnostic(.error, subsystem: "computer", event: "task.failed", message: error.localizedDescription)
                log(.error, summary: "Computer-use task failed: \(error.localizedDescription)", appName: activeApplicationTracker.targetApplicationName)
                appendAssistant("I could not run the computer-use task: \(error.localizedDescription)")
                return
            }
        }

        pendingComputerUsePrompt = requestText
        pendingNativeComputerUseContinuation = nil
        appendAssistant("I reached the action limit after \(executedActionCount) step\(executedActionCount == 1 ? "" : "s"). Ask me to continue if the task is not finished.")
    }

    private func runNativeComputerUseTask(requestText: String, target: NSRunningApplication) async -> Bool {
        do {
            let initial = try await agentRuntime.startNativeComputerUse(
                for: target,
                prompt: requestText,
                conversationContext: conversationContextSummary(for: requestText)
            )
            record(
                result: AgentResult(
                    text: initial.response.outputText ?? "Native computer-use response",
                    provider: .openAI(model: openAIClient.computerUseModel),
                    capturedScreen: initial.capturedScreen
                ),
                appName: initial.appName
            )

            return await runNativeComputerUseLoop(
                requestText: requestText,
                initialResponse: initial.response,
                target: target,
                initialExecutedActionCount: 0,
                announceFirstAction: true
            )
        } catch {
            diagnostic(.warning, subsystem: "computer", event: "native.start_failed", message: error.localizedDescription)
            return false
        }
    }

    private func continueConfirmedNativeComputerUse(_ pending: PendingNativeComputerUseConfirmation) async {
        guard openAIClient.isConfigured else {
            appendAssistant("General computer control needs OpenAI configured. Add an API key in Settings, then ask again.")
            return
        }

        guard let target = NSRunningApplication(processIdentifier: pending.targetProcessIdentifier) else {
            appendAssistant("I cannot continue because \(pending.targetAppName ?? "the target app") is no longer running.")
            return
        }

        do {
            appendAssistant("Confirmation received. Continuing native computer control, then checking the screen.")
            let next = try await agentRuntime.continueNativeComputerUse(
                for: target,
                previousResponseID: pending.previousResponseID,
                callID: pending.callID,
                acknowledgedSafetyChecks: pending.safetyChecks
            )
            record(
                result: AgentResult(
                    text: next.response.outputText ?? "Native computer-use continuation",
                    provider: .openAI(model: openAIClient.computerUseModel),
                    capturedScreen: next.capturedScreen
                ),
                appName: next.appName
            )

            _ = await runNativeComputerUseLoop(
                requestText: pending.originalRequest,
                initialResponse: next.response,
                target: target,
                initialExecutedActionCount: 0,
                announceFirstAction: false
            )
        } catch {
            diagnostic(.error, subsystem: "computer", event: "native.confirmed_continue_failed", message: error.localizedDescription)
            log(.error, summary: "Native computer-use confirmed continuation failed: \(error.localizedDescription)", appName: pending.targetAppName)
            appendAssistant("Native computer control could not continue after confirmation: \(error.localizedDescription)")
        }
    }

    private func continuePendingNativeComputerUse(_ pending: PendingNativeComputerUseContinuation) async {
        guard openAIClient.isConfigured else {
            appendAssistant("General computer control needs OpenAI configured. Add an API key in Settings, then ask again.")
            return
        }

        guard let target = NSRunningApplication(processIdentifier: pending.targetProcessIdentifier) else {
            appendAssistant("I cannot continue because \(pending.targetAppName ?? "the target app") is no longer running.")
            return
        }

        appendAssistant("Continuing native computer control, then checking the screen.")
        _ = await runNativeComputerUseLoop(
            requestText: pending.originalRequest,
            initialResponse: pending.response,
            target: target,
            initialExecutedActionCount: 0,
            announceFirstAction: false
        )
    }

    private func runNativeComputerUseLoop(
        requestText: String,
        initialResponse: NativeComputerUseResponse,
        target: NSRunningApplication,
        initialExecutedActionCount: Int,
        announceFirstAction: Bool
    ) async -> Bool {
        let maxTurns = 12
        var executedActionCount = initialExecutedActionCount
        var response = initialResponse

        for iteration in 1...maxTurns {
            guard let call = response.calls.first else {
                pendingNativeComputerUseContinuation = nil
                appendAssistant(response.outputText ?? (executedActionCount > 0 ? "Done." : "The native computer-use planner did not request any action."))
                return true
            }

            if call.pendingSafetyChecks.isEmpty == false {
                pendingComputerUsePrompt = nil
                pendingNativeComputerUseContinuation = nil
                pendingNativeComputerUseConfirmation = PendingNativeComputerUseConfirmation(
                    originalRequest: requestText,
                    previousResponseID: response.responseID,
                    callID: call.callID,
                    safetyChecks: call.pendingSafetyChecks,
                    targetProcessIdentifier: target.processIdentifier,
                    targetAppName: target.localizedName ?? target.bundleIdentifier
                )
                let checks = call.pendingSafetyChecks.map { $0.message }.filter { $0.isEmpty == false }
                appendAssistant("This needs confirmation before I continue. \(checks.first ?? "The computer-use model raised a safety check.") Reply yes to continue, cancel to stop, or tell me what to change.")
                return true
            }

            guard call.actions.isEmpty == false else {
                pendingNativeComputerUseContinuation = nil
                appendAssistant("The native computer-use model returned an empty action batch.")
                return true
            }

            let actionBatch = ComputerUseActionSequencer.executablePrefixBeforeObservation(call.actions)

            if iteration == 1, announceFirstAction {
                if actionBatch.executableActions.isEmpty {
                    appendAssistant("Using native computer control. Capturing the screen, then continuing.")
                } else {
                    appendAssistant("Using native computer control. Executing \(actionBatch.executableActions.count) step\(actionBatch.executableActions.count == 1 ? "" : "s"), then checking the screen.")
                }
            }

            if actionBatch.skippedActionCount > 0 {
                diagnostic(.warning, subsystem: "computer", event: "native.actions_skipped_after_screenshot", message: "Skipped native actions after screenshot boundary", metadata: [
                    "iteration": "\(iteration)",
                    "skipped": "\(actionBatch.skippedActionCount)",
                    "target": target.localizedName ?? target.bundleIdentifier ?? "unknown"
                ])
            }

            let executions = actionBatch.executableActions.isEmpty
                ? []
                : actionExecutor.executeComputerUseActions(actionBatch.executableActions, targetApp: target)
            executedActionCount += executions.count
            let failed = executions.filter { $0.succeeded == false }

            diagnostic(.info, subsystem: "computer", event: "native.actions_executed", message: "Native computer-use actions executed", metadata: [
                "iteration": "\(iteration)",
                "actions": "\(executions.count)",
                "failed": "\(failed.count)",
                "model_actions": "\(call.actions.count)",
                "screenshot_requested": "\(actionBatch.requestedScreenshot)",
                "target": target.localizedName ?? target.bundleIdentifier ?? "unknown"
            ])
            log(.textFill, summary: "Executed native computer-use action batch", appName: target.localizedName ?? target.bundleIdentifier, metadata: [
                "actions": "\(executions.count)",
                "failed": "\(failed.count)",
                "screenshot_requested": "\(actionBatch.requestedScreenshot)"
            ])

            if executions.isEmpty == false, failed.count == executions.count {
                appendAssistant("I tried the native computer-use actions, but none could be executed: \(failed.map(\.summary).joined(separator: "; ")).")
                return true
            }

            try? await Task.sleep(nanoseconds: actionBatch.requestedScreenshot ? 250_000_000 : 650_000_000)

            do {
                let next = try await agentRuntime.continueNativeComputerUse(
                    for: target,
                    previousResponseID: response.responseID,
                    callID: call.callID
                )
                response = next.response
                record(
                    result: AgentResult(
                        text: response.outputText ?? "Native computer-use continuation",
                        provider: .openAI(model: openAIClient.computerUseModel),
                        capturedScreen: next.capturedScreen
                    ),
                    appName: next.appName
                )
            } catch {
                diagnostic(.error, subsystem: "computer", event: "native.continue_failed", message: error.localizedDescription)
                log(.error, summary: "Native computer-use continuation failed: \(error.localizedDescription)", appName: target.localizedName ?? target.bundleIdentifier)
                appendAssistant("Native computer control stopped after \(executedActionCount) step\(executedActionCount == 1 ? "" : "s"): \(error.localizedDescription)")
                return true
            }
        }

        if let call = response.calls.first {
            if call.pendingSafetyChecks.isEmpty == false {
                pendingComputerUsePrompt = nil
                pendingNativeComputerUseContinuation = nil
                pendingNativeComputerUseConfirmation = PendingNativeComputerUseConfirmation(
                    originalRequest: requestText,
                    previousResponseID: response.responseID,
                    callID: call.callID,
                    safetyChecks: call.pendingSafetyChecks,
                    targetProcessIdentifier: target.processIdentifier,
                    targetAppName: target.localizedName ?? target.bundleIdentifier
                )
                let checks = call.pendingSafetyChecks.map { $0.message }.filter { $0.isEmpty == false }
                appendAssistant("Native computer control paused for confirmation after \(executedActionCount) step\(executedActionCount == 1 ? "" : "s"). \(checks.first ?? "The computer-use model raised a safety check.") Reply yes to continue, cancel to stop, or tell me what to change.")
                return true
            }

            guard call.actions.isEmpty == false else {
                pendingNativeComputerUseContinuation = nil
                appendAssistant("The native computer-use model returned an empty action batch after \(executedActionCount) step\(executedActionCount == 1 ? "" : "s").")
                return true
            }

            pendingComputerUsePrompt = nil
            pendingNativeComputerUseConfirmation = nil
            pendingNativeComputerUseContinuation = PendingNativeComputerUseContinuation(
                originalRequest: requestText,
                response: response,
                targetProcessIdentifier: target.processIdentifier,
                targetAppName: target.localizedName ?? target.bundleIdentifier
            )
            appendAssistant("Native computer control paused at the action limit after \(executedActionCount) step\(executedActionCount == 1 ? "" : "s"). Reply continue to resume the same task, cancel to stop, or tell me what to change.")
            return true
        }

        pendingNativeComputerUseContinuation = nil
        appendAssistant(response.outputText ?? (executedActionCount > 0 ? "Done." : "The native computer-use planner did not request any more actions."))
        return true
    }

    private func createScreenGroundedFillPlan(requestText: String) async {
        guard let target = activeApplicationTracker.targetApplication else {
            diagnostic(.warning, subsystem: "action", event: "screen_fill.no_target", message: "Screen-grounded fill requested without target application")
            appendAssistant("Switch to the app with the value and field, then ask again.")
            return
        }

        do {
            let visibleSources = try await visibleTextSources(for: target)
            let visibleText = visibleSources.combinedText
            let requestedValues = parseVariableValues(from: requestText)
            if requestedValues.isEmpty == false,
               try createBatchScreenFillPlan(values: requestedValues, target: target) {
                return
            }

            let intent = screenGroundedFillIntent(from: requestText)
            if let targetLabel = intent.targetLabel,
               let resolved = resolveScreenGroundedValue(intent.source, visibleText: visibleText) {
                if resolved.remember {
                    rememberedVisibleValue = resolved.value
                }

                try createFieldFillPlan(
                    value: resolved.value,
                    targetLabel: targetLabel,
                    target: target,
                    source: resolved.sourceDescription
                )
                return
            }

            if let suggestion = try await aiScreenFillSuggestion(for: target, requestText: requestText, visibleText: visibleText) {
                try createFieldFillPlan(
                    value: suggestion.value,
                    targetLabel: suggestion.targetLabel,
                    target: target,
                    source: suggestion.sourceDescription
                )
                return
            }

            if intent.targetLabel == nil {
                diagnostic(.warning, subsystem: "action", event: "screen_fill.no_target_field", message: "Screen-grounded fill request is missing destination field")
                appendAssistant("I need the destination field before I can plan this. Say which visible label or field should receive the value.")
                return
            }

            diagnostic(.warning, subsystem: "action", event: "screen_fill.no_source_value", message: "Screen-grounded fill request is missing source value", metadata: [
                "targetField": intent.targetLabel ?? "unknown"
            ])
            appendAssistant("I found the destination as \(intent.targetLabel ?? "the requested field"), but I need the source value. Say the visible value type, the visible row/position, or quote the exact value.")
        } catch {
            diagnostic(.error, subsystem: "action", event: "screen_fill.failed", message: error.localizedDescription)
            log(.error, summary: "Screen-grounded fill failed: \(error.localizedDescription)", appName: activeApplicationTracker.targetApplicationName)
            appendAssistant("I could not plan that fill from the screen: \(error.localizedDescription)")
        }
    }

    private func createRememberedBatchFillPlan() async {
        guard let target = activeApplicationTracker.targetApplication else {
            diagnostic(.warning, subsystem: "action", event: "remembered_batch.no_target", message: "Remembered batch fill requested without target application")
            appendAssistant("Switch to the app with the fields to update, then ask again.")
            return
        }

        do {
            _ = try await visibleTextSources(for: target)
            _ = try createBatchScreenFillPlan(values: rememberedVariables.values, target: target)
        } catch {
            diagnostic(.error, subsystem: "action", event: "remembered_batch.failed", message: error.localizedDescription)
            appendAssistant("I could not prepare the remembered updates: \(error.localizedDescription)")
        }
    }

    @discardableResult
    private func createBatchScreenFillPlan(values: [String: String], target: NSRunningApplication) throws -> Bool {
        let orderedKeys = rememberedVariables.order.filter { values[$0] != nil }
            + values.keys.sorted().filter { key in
                rememberedVariables.order.contains(key) == false
            }
        let requests = orderedKeys.compactMap { key -> FillCommandValue? in
            guard let value = values[key] else { return nil }
            return FillCommandValue(label: key, value: value)
        }

        return try createBatchScreenFillPlan(requests: requests, target: target)
    }

    @discardableResult
    private func createBatchScreenFillPlan(
        requests: [FillCommandValue],
        target: NSRunningApplication,
        reportMissingLabels: Bool = true,
        noMatchMessage: String = "I found the values you provided, but I could not match any of their labels to controllable or visible fields on the current screen.",
        source: String = "prompt value"
    ) throws -> Bool {
        let window = try accessibilityReader.focusedWindowElement(for: target)
        var items: [TextFillDraftItem] = []
        var missingLabels: [String] = []

        for request in requests {
            let key = request.label.trimmingCharacters(in: .whitespacesAndNewlines)
            let value = request.value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard key.isEmpty == false,
                  value.isEmpty == false
            else {
                continue
            }

            guard FormFillPolicy.isSensitiveLabel(key) == false else {
                missingLabels.append(key)
                continue
            }

            if let field = bestField(in: window, matching: key) {
                let displayLabel = field.label.isEmpty ? key : field.label
                items.append(TextFillDraftItem(
                    value: value,
                    fieldLabel: displayLabel,
                    target: .accessibility(field.element, field.frame)
                ))
            } else if let visualField = bestVisualRowValueField(matching: key) {
                items.append(TextFillDraftItem(
                    value: value,
                    fieldLabel: visualField.label,
                    target: .visual(visualField.frame)
                ))
            } else {
                missingLabels.append(key)
            }
        }

        guard items.isEmpty == false else {
            diagnostic(.warning, subsystem: "action", event: "batch_fill.no_matches", message: "No requested fields could be matched on screen", metadata: [
                "requested": "\(requests.count)",
                "target": target.localizedName ?? target.bundleIdentifier ?? "unknown"
            ])
            appendAssistant(noMatchMessage)
            return false
        }

        let steps = items.map { item in
            ActionPlanStep(
                operation: .setFieldText,
                label: item.fieldLabel,
                redactedValue: ActionPlanFactory.redacted(item.value),
                metadata: [
                    "characters": "\(item.value.count)",
                    "source": source
                ]
            )
        }
        let plan = ActionPlan(
            kind: .textFill,
            title: "Update \(items.count) visible field\(items.count == 1 ? "" : "s")",
            targetAppName: target.localizedName ?? target.bundleIdentifier,
            risk: .medium,
            steps: steps
        )

        formPlan = nil
        pendingFormFillDraft = nil
        pendingFocusedTextValue = nil
        pendingTargetedTextFill = nil
        pendingVisualTextFill = nil
        pendingBatchTextFill = items
        pendingActionPlan = plan
        diagnostic(.info, subsystem: "action", event: "batch_fill.plan", message: "Batch screen-grounded fill action plan created", metadata: [
            "matched": "\(items.count)",
            "missing": "\(missingLabels.count)",
            "target": target.localizedName ?? target.bundleIdentifier ?? "unknown"
        ])
        log(.actionPlanCreated, summary: "Created batch screen-grounded fill action plan", appName: plan.targetAppName, metadata: [
            "fields": "\(items.count)",
            "missing": "\(missingLabels.count)"
        ])

        if missingLabels.isEmpty || reportMissingLabels == false {
            appendAssistant("I prepared \(items.count) visible field update\(items.count == 1 ? "" : "s"). Review the action plan, then Apply.")
        } else {
            appendAssistant("I prepared \(items.count) visible field update\(items.count == 1 ? "" : "s"). I could not locate: \(missingLabels.joined(separator: ", ")). Review the action plan, then Apply.")
        }
        return true
    }

    private func createFieldFillPlan(value: String, targetLabel: String, target: NSRunningApplication, source: String) throws {
        let window = try accessibilityReader.focusedWindowElement(for: target)

        guard FormFillPolicy.isSensitiveLabel(targetLabel) == false else {
            diagnostic(.warning, subsystem: "action", event: "screen_fill.sensitive_target", message: "Sensitive field fill refused", metadata: [
                "targetField": targetLabel
            ])
            appendAssistant("I will not fill sensitive fields such as passwords, payment details, or security codes.")
            return
        }

        if let field = bestField(in: window, matching: targetLabel) {
            let displayLabel = field.label.isEmpty ? "\(targetLabel.capitalized) field" : field.label
            guard let plan = ActionPlanFactory.fieldFillPlan(value: value, fieldLabel: displayLabel, targetAppName: target.localizedName ?? target.bundleIdentifier, source: source) else {
                appendAssistant("I found a value, but it was empty after cleanup.")
                return
            }

            formPlan = nil
            pendingFormFillDraft = nil
            pendingFocusedTextValue = nil
            pendingVisualTextFill = nil
            pendingBatchTextFill = nil
            pendingTargetedTextFill = TargetedTextFillDraft(
                element: field.element,
                value: value,
                fieldLabel: displayLabel,
                frame: field.frame
            )
            pendingActionPlan = plan
            rememberedVisibleValue = value
            rememberedTargetLabel = targetLabel
            diagnostic(.info, subsystem: "action", event: "screen_fill.plan", message: "Screen-grounded field fill action plan created", metadata: [
                "target": plan.targetAppName ?? "unknown",
                "field": displayLabel,
                "source": source,
                "targetSource": "accessibility",
                "valueCharacters": "\(value.count)"
            ])
            log(.actionPlanCreated, summary: "Created screen-grounded field fill action plan", appName: plan.targetAppName, metadata: [
                "kind": plan.kind.rawValue,
                "source": source
            ])
            appendAssistant("Plan: I found \(value), matched the \(displayLabel), and prepared an Apply action to fill it.")
            return
        }

        if let visualField = bestVisualField(matching: targetLabel) {
            let displayLabel = visualField.label
            guard let plan = ActionPlanFactory.fieldFillPlan(value: value, fieldLabel: displayLabel, targetAppName: target.localizedName ?? target.bundleIdentifier, source: source) else {
                appendAssistant("I found a value, but it was empty after cleanup.")
                return
            }

            formPlan = nil
            pendingFormFillDraft = nil
            pendingFocusedTextValue = nil
            pendingTargetedTextFill = nil
            pendingVisualTextFill = VisualTextFillDraft(
                value: value,
                fieldLabel: displayLabel,
                frame: visualField.frame
            )
            pendingActionPlan = plan
            rememberedVisibleValue = value
            rememberedTargetLabel = targetLabel
            diagnostic(.info, subsystem: "action", event: "screen_fill.visual_plan", message: "Screen-grounded visual field fill action plan created", metadata: [
                "target": target.localizedName ?? target.bundleIdentifier ?? "unknown",
                "field": displayLabel,
                "source": source,
                "targetSource": "screen OCR",
                "valueCharacters": "\(value.count)"
            ])
            log(.actionPlanCreated, summary: "Created visual field fill action plan", appName: target.localizedName ?? target.bundleIdentifier, metadata: [
                "kind": plan.kind.rawValue,
                "source": source
            ])
            appendAssistant("Plan: I found \(value), located the visible \(displayLabel), and prepared an Apply action to fill it.")
            return
        }

        rememberedVisibleValue = value
        rememberedTargetLabel = targetLabel
        diagnostic(.warning, subsystem: "action", event: "screen_fill.no_target_field_match", message: "No matching accessible or visual field found", metadata: [
            "target": target.localizedName ?? target.bundleIdentifier ?? "unknown",
            "targetField": targetLabel
        ])
        appendAssistant("I found the value, but I could not locate the \(targetLabel) field well enough to control it.")
    }

    private func aiScreenFillSuggestion(for target: NSRunningApplication, requestText: String, visibleText: String) async throws -> ScreenFillSuggestion? {
        guard openAIClient.isConfigured else {
            return nil
        }

        guard let suggestion = try await agentRuntime.planScreenFill(
            for: target,
            prompt: requestText,
            conversationContext: conversationContextSummary(for: requestText)
        ) else {
            return nil
        }

        guard suggestedValueIsGrounded(suggestion.value, requestText: requestText, visibleText: visibleText) else {
            diagnostic(.warning, subsystem: "action", event: "screen_fill.ai_ungrounded", message: "AI fill suggestion was not grounded in prompt, memory, or visible text", metadata: [
                "target": target.localizedName ?? target.bundleIdentifier ?? "unknown",
                "targetField": suggestion.targetLabel,
                "valueCharacters": "\(suggestion.value.count)"
            ])
            return nil
        }

        diagnostic(.info, subsystem: "action", event: "screen_fill.ai_suggestion", message: "AI visual planner suggested a fill action", metadata: [
            "target": target.localizedName ?? target.bundleIdentifier ?? "unknown",
            "targetField": suggestion.targetLabel,
            "confidence": "\(suggestion.confidence)"
        ])
        return suggestion
    }

    private func suggestedValueIsGrounded(_ value: String, requestText: String, visibleText: String) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.isEmpty == false else {
            return false
        }

        if requestText.localizedCaseInsensitiveContains(trimmed)
            || visibleText.localizedCaseInsensitiveContains(trimmed) {
            return true
        }

        if rememberedVisibleValue?.caseInsensitiveCompare(trimmed) == .orderedSame {
            return true
        }

        return rememberedVariables.values.values.contains { remembered in
            remembered.caseInsensitiveCompare(trimmed) == .orderedSame
        }
    }

    private func visibleTextSources(for target: NSRunningApplication) async throws -> VisibleTextSources {
        let window = try accessibilityReader.focusedWindowElement(for: target)
        let accessibilityText = visibleStrings(from: window).joined(separator: "\n")
        let ocrResult = await recognizedScreenTextForAction()
        lastOCRResult = ocrResult

        diagnostic(.info, subsystem: "action", event: "visible_text.sources", message: "Visible text sources collected", metadata: [
            "accessibilityEmails": "\(VisibleValueExtractor.emails(in: accessibilityText).count)",
            "ocrEmails": "\(VisibleValueExtractor.emails(in: ocrResult?.text ?? "").count)",
            "target": target.localizedName ?? target.bundleIdentifier ?? "unknown"
        ])

        return VisibleTextSources(accessibilityText: accessibilityText, ocrResult: ocrResult)
    }

    private func recognizedScreenTextForAction() async -> ScreenOCRResult? {
        do {
            captureStatus.state = .capturing
            let image = try await screenCaptureService.captureDisplayImage()
            let result = try screenTextRecognizer.recognize(in: image)

            captureStatus.state = .idle
            captureStatus.captureCount += 1
            captureStatus.lastCapturedAt = Date()
            captureStatus.lastCaptureSize = "\(image.width)x\(image.height)"
            persistAppState()

            diagnostic(.info, subsystem: "capture", event: "ocr.completed", message: "Screen OCR completed for action planning", metadata: [
                "size": "\(image.width)x\(image.height)",
                "emails": "\(VisibleValueExtractor.emails(in: result.text).count)"
            ])
            log(.screenCapture, summary: "Captured screen OCR for action planning", appName: activeApplicationTracker.targetApplicationName, metadata: [
                "size": "\(image.width)x\(image.height)"
            ])
            return result
        } catch {
            captureStatus.state = .idle
            diagnostic(.warning, subsystem: "capture", event: "ocr.failed", message: error.localizedDescription)
            return nil
        }
    }

    private func screenGroundedFillIntent(from text: String) -> ScreenGroundedFillIntent {
        let lowercased = text.lowercased()
        let targetLabel = destinationLabel(from: text)
            ?? replacementTargetLabel(from: text)
            ?? (referencesRememberedTarget(lowercased) ? rememberedTargetLabel : nil)

        if let remembered = rememberedVariables.firstMentioned(in: text) {
            return ScreenGroundedFillIntent(source: .rememberedNamed(remembered.key), targetLabel: targetLabel)
        }

        if referencesRememberedValue(lowercased) {
            return ScreenGroundedFillIntent(source: .remembered, targetLabel: targetLabel)
        }

        if let visibleKind = visibleValueKind(from: lowercased) {
            return ScreenGroundedFillIntent(
                source: .visible(kind: visibleKind, ordinal: visibleValueOrdinal(from: lowercased)),
                targetLabel: targetLabel
            )
        }

        if let explicitValue = explicitValueFromPrompt(text, targetLabel: targetLabel) {
            return ScreenGroundedFillIntent(source: .explicit(explicitValue), targetLabel: targetLabel)
        }

        return ScreenGroundedFillIntent(source: .unknown, targetLabel: targetLabel)
    }

    private func resolveScreenGroundedValue(_ source: ScreenGroundedValueSource, visibleText: String) -> (value: String, sourceDescription: String, remember: Bool)? {
        switch source {
        case .explicit(let value):
            return (value, "prompt value", false)
        case .visible(let kind, let ordinal):
            let values = kind.values(in: visibleText)
            let index = max((ordinal ?? 1) - 1, 0)
            guard values.indices.contains(index) else { return nil }
            let sourceDescription = ordinal.map { "\(kind.displayName) #\($0)" } ?? kind.displayName
            return (values[index], sourceDescription, true)
        case .rememberedNamed(let key):
            guard let value = rememberedVariables.value(named: key) else { return nil }
            return (value, "remembered value for \(key)", false)
        case .remembered:
            if let rememberedVisibleValue {
                return (rememberedVisibleValue, "remembered visible value", false)
            }
            if let key = rememberedVariables.order.last,
               let value = rememberedVariables.values[key] {
                return (value, "remembered value for \(key)", false)
            }
            return nil
        case .unknown:
            return nil
        }
    }

    private func destinationLabel(from text: String) -> String? {
        let lowercased = text.lowercased()
        if let commandTarget = commandTargetLabel(from: lowercased) {
            return commandTarget
        }

        let markers = [" into ", " in ", " on ", " to ", " for "]
        for marker in markers {
            guard let range = lowercased.range(of: marker, options: .backwards) else { continue }
            let suffix = String(text[range.upperBound...])
            if let cleaned = cleanFieldLabel(suffix) {
                return cleaned
            }
        }

        if let fieldLabel = labelBeforeFieldKeyword(in: text) {
            return fieldLabel
        }

        return nil
    }

    private func replacementTargetLabel(from text: String) -> String? {
        guard text.lowercased().hasPrefix("replace "),
              let withRange = text.range(of: " with ", options: [.caseInsensitive, .backwards])
        else {
            return nil
        }

        let subjectStart = text.index(text.startIndex, offsetBy: "replace ".count)
        let rawSubject = String(text[subjectStart..<withRange.lowerBound])
        guard let subject = cleanFieldLabel(rawSubject) else {
            return rememberedTargetLabel
        }

        let normalizedSubject = normalizedFieldText(subject)
        let valueLikeSubjects = [
            "email",
            "e mail",
            "email address",
            "e mail address",
            "phone",
            "phone number",
            "mobile",
            "url",
            "link",
            "value",
            "visible value",
            "current value",
            "current text",
            "text"
        ]

        if valueLikeSubjects.contains(normalizedSubject),
           let rememberedTargetLabel {
            return rememberedTargetLabel
        }

        return subject
    }

    private func commandTargetLabel(from lowercased: String) -> String? {
        for command in ["search", "find"] {
            if lowercased == command || lowercased.hasPrefix("\(command) ") {
                return command
            }
        }
        return nil
    }

    private func labelBeforeFieldKeyword(in text: String) -> String? {
        let words = text
            .replacingOccurrences(of: ",", with: " ")
            .split(separator: " ")
            .map(String.init)
        guard let fieldIndex = words.lastIndex(where: { ["field", "box", "input"].contains($0.lowercased()) }),
              fieldIndex > words.startIndex
        else {
            return nil
        }

        let beforeIndex = words.index(before: fieldIndex)
        return cleanFieldLabel(words[beforeIndex])
    }

    private func explicitValueFromPrompt(_ text: String, targetLabel: String?) -> String? {
        if let quotedValue = firstQuotedValue(in: text) {
            return quotedValue
        }

        let lowercased = text.lowercased()
        if let withRange = lowercased.range(of: " with ", options: .backwards) {
            let candidate = String(text[withRange.upperBound...])
            if let cleaned = cleanPromptValue(candidate) {
                return cleaned
            }
        }

        let commandPrefixes = ["fill ", "put ", "type ", "input ", "set ", "search for ", "search ", "find "]
        var remainder = text.trimmingCharacters(in: .whitespacesAndNewlines)
        for prefix in commandPrefixes {
            if let value = valueAfterCaseInsensitivePrefix(remainder, prefix: prefix) {
                remainder = value
                break
            }
        }

        if let targetLabel {
            for marker in [" into ", " in ", " on ", " to ", " for "] {
                if let range = remainder.lowercased().range(of: marker, options: .backwards) {
                    remainder = String(remainder[..<range.lowerBound])
                    break
                }
            }

            let cleanedTarget = cleanFieldLabel(targetLabel)?.lowercased()
            let cleanedRemainder = cleanPromptValue(remainder)
            if let cleanedRemainder,
               let cleanedTarget,
               cleanedRemainder.lowercased() != cleanedTarget,
               cleanedRemainder.lowercased() != "the \(cleanedTarget)" {
                return cleanedRemainder
            }
        }

        return nil
    }

    private func firstQuotedValue(in text: String) -> String? {
        let pattern = #"["']([^"']+)["']"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..<text.endIndex, in: text)),
              match.numberOfRanges > 1,
              let range = Range(match.range(at: 1), in: text)
        else {
            return nil
        }

        return cleanPromptValue(String(text[range]))
    }

    private func referencesRememberedValue(_ lowercased: String) -> Bool {
        lowercased.contains(" it ")
            || lowercased.hasPrefix("it ")
            || lowercased.hasSuffix(" it")
            || lowercased.contains(" them ")
            || lowercased.hasPrefix("them ")
            || lowercased.hasSuffix(" them")
            || lowercased.contains(" these ")
            || lowercased.hasPrefix("these ")
            || lowercased.hasSuffix(" these")
            || lowercased.contains(" copied")
            || lowercased.contains("clipboard")
            || lowercased.contains("last value")
            || lowercased.contains("remembered value")
    }

    private func referencesRememberedTarget(_ lowercased: String) -> Bool {
        lowercased.contains(" there")
            || lowercased.contains(" that field")
            || lowercased.contains(" same field")
            || lowercased.contains(" current field")
    }

    private func visibleValueKind(from lowercased: String) -> VisibleValueKind? {
        if lowercased.contains("email") || lowercased.contains("e-mail") {
            return .email
        }

        if lowercased.contains("phone") || lowercased.contains("mobile") || lowercased.contains("telephone") {
            return .phone
        }

        if lowercased.contains("url") || lowercased.contains("website") || lowercased.contains("link") {
            return .url
        }

        if lowercased.contains("visible value")
            || lowercased.contains("screen value")
            || lowercased.contains("value from the screen")
            || lowercased.contains("value on the screen") {
            return .any
        }

        return nil
    }

    private func visibleValueOrdinal(from lowercased: String) -> Int? {
        if lowercased.contains("any ") {
            return nil
        }

        let numericPattern = #"(?<!\d)(\d+)(?:st|nd|rd|th)?(?:\s+(?:visible|row|line|table|list|entry|record|address))*\s+(?:value|e-?mail|e-?mail\s+address|phone|mobile|telephone|url|website|link)\b"#
        if let regex = try? NSRegularExpression(pattern: numericPattern, options: [.caseInsensitive]),
           let match = regex.firstMatch(in: lowercased, range: NSRange(lowercased.startIndex..<lowercased.endIndex, in: lowercased)),
           match.numberOfRanges > 1,
           let range = Range(match.range(at: 1), in: lowercased),
           let value = Int(lowercased[range]),
           value > 0 {
            return value
        }

        let rowAfterValuePattern = #"(?:value|e-?mail|e-?mail\s+address|phone|mobile|telephone|url|website|link)\D{0,32}(?<!\d)(\d+)(?:st|nd|rd|th)?\s+(?:row|line|entry|record)\b"#
        if let regex = try? NSRegularExpression(pattern: rowAfterValuePattern, options: [.caseInsensitive]),
           let match = regex.firstMatch(in: lowercased, range: NSRange(lowercased.startIndex..<lowercased.endIndex, in: lowercased)),
           match.numberOfRanges > 1,
           let range = Range(match.range(at: 1), in: lowercased),
           let value = Int(lowercased[range]),
           value > 0 {
            return value
        }

        let ordinals = [
            "first": 1,
            "second": 2,
            "third": 3,
            "fourth": 4,
            "fifth": 5,
            "sixth": 6,
            "seventh": 7,
            "eighth": 8,
            "ninth": 9,
            "tenth": 10,
            "eleventh": 11,
            "twelfth": 12,
            "thirteenth": 13,
            "fourteenth": 14,
            "fifteenth": 15,
            "sixteenth": 16,
            "seventeenth": 17,
            "eighteenth": 18,
            "nineteenth": 19,
            "twentieth": 20
        ]
        let valueWords = ["value", "email", "e-mail", "email address", "e-mail address", "phone", "mobile", "telephone", "url", "website", "link"]
        for (word, value) in ordinals {
            if valueWords.contains(where: { lowercased.contains("\(word) \($0)") }) {
                return value
            }
        }

        return nil
    }

    private func cleanPromptValue(_ value: String) -> String? {
        var result = value.trimmingCharacters(in: .whitespacesAndNewlines)
        for prefix in ["the ", "a ", "an "] {
            if result.lowercased().hasPrefix(prefix) {
                result = String(result.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
                break
            }
        }

        let vagueValues = [
            "value",
            "the value",
            "a value",
            "any value",
            "screen value",
            "value from the screen",
            "first value"
        ]
        guard result.isEmpty == false,
              vagueValues.contains(result.lowercased()) == false
        else {
            return nil
        }

        return result
    }

    private func cleanFieldLabel(_ label: String) -> String? {
        var result = label
            .replacingOccurrences(of: "`", with: "")
            .replacingOccurrences(of: "\"", with: "")
            .replacingOccurrences(of: "'", with: "")
            .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ".,:;!?")))

        let removableWords = ["the", "a", "an", "field", "box", "input", "there", "current", "one"]
        var words = result.split(separator: " ").map(String.init)
        words.removeAll { removableWords.contains($0.lowercased()) }
        result = words.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)

        let vagueTargets = ["", "field", "box", "input", "one", "one field", "some field", "target"]
        guard vagueTargets.contains(result.lowercased()) == false else {
            return nil
        }

        return result
    }

    private func valueAfterCaseInsensitivePrefix(_ value: String, prefix: String) -> String? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.lowercased().hasPrefix(prefix.lowercased()) else {
            return nil
        }

        return String(trimmed.dropFirst(prefix.count))
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func rememberContext(from text: String) {
        let variableValues = parseVariableValues(from: text)
        if variableValues.isEmpty == false {
            rememberedVariables.merge(variableValues)
            rememberedTaskIntent = "Use remembered user-provided values when the user asks to fill, replace, or update matching visible fields."
            diagnostic(.info, subsystem: "memory", event: "variables.remembered", message: "Remembered user-provided variable values", metadata: [
                "keys": variableValues.keys.sorted().joined(separator: ",")
            ])
        }

        let lowercased = text.lowercased()
        if lowercased.contains("fill in these")
            || lowercased.contains("fill them")
            || lowercased.contains("replace them")
            || lowercased.contains("update them") {
            rememberedTaskIntent = "Update visible matching fields or rows using remembered user-provided values."
        }
    }

    private func parseVariableValues(from text: String) -> [String: String] {
        let lines = text
            .split(whereSeparator: \.isNewline)
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.isEmpty == false }
        var result: [String: String] = [:]
        var currentKey: String?
        var currentValueParts: [String] = []

        func flush() {
            guard let key = currentKey else { return }
            let value = currentValueParts
                .joined(separator: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if value.isEmpty == false {
                result[key] = value
            }
            currentKey = nil
            currentValueParts = []
        }

        for line in lines {
            let parts = line.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
            if parts.count == 2 {
                let rawKey = cleanRememberedKey(String(parts[0]))
                if isRememberableKey(rawKey) {
                    flush()
                    currentKey = rawKey
                    let value = String(parts[1]).trimmingCharacters(in: .whitespacesAndNewlines)
                    if value.isEmpty == false {
                        currentValueParts.append(value)
                    }
                    continue
                }
            }

            if currentKey != nil {
                currentValueParts.append(line)
            }
        }

        flush()
        return result
    }

    private func cleanRememberedKey(_ key: String) -> String {
        var words = key
            .replacingOccurrences(of: "`", with: "")
            .replacingOccurrences(of: "\"", with: "")
            .replacingOccurrences(of: "'", with: "")
            .split(separator: " ")
            .map(String.init)

        if let markerIndex = words.lastIndex(where: { ["field", "fields", "value", "values"].contains($0.lowercased()) }) {
            let afterMarker = words[words.index(after: markerIndex)...]
            if afterMarker.isEmpty == false {
                return afterMarker.joined(separator: " ")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }

        while let first = words.first,
              ["update", "replace", "fill", "set", "put", "this", "these", "those", "in"].contains(first.lowercased()) {
            words.removeFirst()
        }

        return words.joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func isRememberableKey(_ key: String) -> Bool {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.isEmpty == false,
              trimmed.count <= 64
        else {
            return false
        }

        let lowered = trimmed.lowercased()
        guard lowered != "http",
              lowered != "https",
              lowered != "plan",
              lowered != "safe next action plan"
        else {
            return false
        }

        guard trimmed.split(separator: " ").count <= 5 else {
            return false
        }

        let allowed = CharacterSet.alphanumerics
            .union(CharacterSet(charactersIn: " _-./"))
        return trimmed.unicodeScalars.allSatisfy { allowed.contains($0) }
    }

    private func conversationContextSummary(for currentPrompt: String) -> String {
        var sections: [String] = []

        if let task = rememberedTaskIntent {
            sections.append("Current task intent: \(task)")
        }

        if let variables = rememberedVariables.summary {
            sections.append("""
            Remembered user-provided values:
            \(variables)
            """)
        }

        if let value = rememberedVisibleValue {
            sections.append("Remembered visible value: \(value)")
        }

        if let target = rememberedTargetLabel {
            sections.append("Remembered destination target: \(target)")
        }

        let recent = recentConversationTranscript(excludingCurrentPrompt: currentPrompt)
        if recent.isEmpty == false {
            sections.append("""
            Recent chat:
            \(recent)
            """)
        }

        return sections.isEmpty ? "No prior context." : sections.joined(separator: "\n\n")
    }

    private func recentConversationTranscript(excludingCurrentPrompt currentPrompt: String) -> String {
        messages
            .suffix(10)
            .filter { message in
                !(message.role == .user && message.text == currentPrompt)
            }
            .map { message in
                let role = message.role == .user ? "User" : "Assistant"
                return "\(role): \(message.text)"
            }
            .joined(separator: "\n")
    }

    private func applyTargetedTextPlan(_ plan: ActionPlan) {
        guard let draft = pendingTargetedTextFill else {
            appendAssistant("The targeted fill plan is missing its field.")
            pendingActionPlan = nil
            return
        }

        let result = actionExecutor.replaceText(
            on: draft.element,
            frame: draft.frame,
            text: draft.value,
            targetApp: actionTargetApplication()
        )
        let retryItem = TextFillDraftItem(
            value: draft.value,
            fieldLabel: draft.fieldLabel,
            target: .accessibility(draft.element, draft.frame)
        )
        rememberRetryableTextFill(retryItem, appName: plan.targetAppName, result: result)
        recordTextFillExecution(result, event: "targeted_text_fill.apply", field: draft.fieldLabel, appName: plan.targetAppName)
        appendTextFillExecutionMessage(
            result,
            verifiedMessage: "Filled \(draft.fieldLabel) with \(draft.value) and confirmed the value.",
            unverifiedMessage: "I attempted to fill \(draft.fieldLabel), but could not confirm the target field changed.",
            failedMessage: "I found \(draft.fieldLabel), but could not fill it."
        )

        pendingTargetedTextFill = nil
        pendingActionPlan = nil
    }

    private func executeTextFillItem(_ item: TextFillDraftItem) -> TextFillExecutionResult {
        switch item.target {
        case .accessibility(let element, let frame):
            return actionExecutor.replaceText(on: element, frame: frame, text: item.value, targetApp: actionTargetApplication())
        case .visual(let frame):
            return actionExecutor.replaceTextVisually(frame: frame, text: item.value, targetApp: actionTargetApplication())
        }
    }

    private func rememberRetryableTextFill(_ item: TextFillDraftItem, appName: String?, result: TextFillExecutionResult) {
        if result.verified {
            retryableTextFill = nil
        } else {
            retryableTextFill = RetryableTextFill(item: item, appName: appName)
        }
    }

    private func retryLastTextFill() {
        guard let retryableTextFill else {
            appendAssistant("There is no failed fill action to retry.")
            return
        }

        let result = executeTextFillItem(retryableTextFill.item)
        rememberRetryableTextFill(retryableTextFill.item, appName: retryableTextFill.appName, result: result)
        recordTextFillExecution(
            result,
            event: "text_fill.retry",
            field: retryableTextFill.item.fieldLabel,
            appName: retryableTextFill.appName
        )
        appendTextFillExecutionMessage(
            result,
            verifiedMessage: "Retried \(retryableTextFill.item.fieldLabel), filled it, and confirmed the value.",
            unverifiedMessage: "Retried \(retryableTextFill.item.fieldLabel) and sent the value, but could not confirm the field changed.",
            failedMessage: "Retried \(retryableTextFill.item.fieldLabel), but still could not fill it."
        )
    }

    private func applyBatchTextPlan(_ plan: ActionPlan) {
        guard let items = pendingBatchTextFill,
              items.isEmpty == false
        else {
            appendAssistant("The batch fill plan is missing its fields.")
            pendingActionPlan = nil
            return
        }

        var verified = 0
        var unverified = 0
        var failed = 0
        var failureDetails: [String] = []

        for item in items {
            let result = executeTextFillItem(item)

            switch result.status {
            case .verified:
                verified += 1
            case .attemptedUnverified:
                unverified += 1
                failureDetails.append("\(item.fieldLabel): \(result.failureReason ?? "not verified")")
                rememberRetryableTextFill(item, appName: plan.targetAppName, result: result)
            case .failed:
                failed += 1
                failureDetails.append("\(item.fieldLabel): \(result.failureReason ?? "failed")")
                rememberRetryableTextFill(item, appName: plan.targetAppName, result: result)
            }
        }

        diagnostic(.info, subsystem: "action", event: "batch_text_fill.apply", message: "Batch text fill attempted", metadata: [
            "fields": "\(items.count)",
            "verified": "\(verified)",
            "unverified": "\(unverified)",
            "failed": "\(failed)"
        ])
        log(.textFill, summary: "Applied batch text fill", appName: plan.targetAppName, metadata: [
            "fields": "\(items.count)",
            "verified": "\(verified)",
            "unverified": "\(unverified)",
            "failed": "\(failed)"
        ])

        var parts: [String] = []
        if verified > 0 {
            parts.append("confirmed \(verified)")
        }
        if unverified > 0 {
            parts.append("attempted \(unverified) without confirmation")
        }
        if failed > 0 {
            parts.append("could not control \(failed)")
        }
        let detail = failureDetails.prefix(2).joined(separator: " ")
        appendAssistant("Batch update result: \(parts.isEmpty ? "no fields were applied" : parts.joined(separator: ", ")).\(detail.isEmpty ? "" : " \(detail)")")

        pendingBatchTextFill = nil
        pendingActionPlan = nil
    }

    private func applyVisualTextPlan(_ plan: ActionPlan) {
        guard let draft = pendingVisualTextFill else {
            appendAssistant("The visual fill plan is missing its field.")
            pendingActionPlan = nil
            return
        }

        let result = actionExecutor.replaceTextVisually(
            frame: draft.frame,
            text: draft.value,
            targetApp: actionTargetApplication()
        )
        let retryItem = TextFillDraftItem(
            value: draft.value,
            fieldLabel: draft.fieldLabel,
            target: .visual(draft.frame)
        )
        rememberRetryableTextFill(retryItem, appName: plan.targetAppName, result: result)
        recordTextFillExecution(result, event: "visual_text_fill.apply", field: draft.fieldLabel, appName: plan.targetAppName, extraMetadata: [
            "frame": "\(Int(draft.frame.minX)),\(Int(draft.frame.minY)),\(Int(draft.frame.width)),\(Int(draft.frame.height))"
        ])
        appendTextFillExecutionMessage(
            result,
            verifiedMessage: "Filled \(draft.fieldLabel) with \(draft.value) and confirmed the value.",
            unverifiedMessage: "I clicked and attempted to fill \(draft.fieldLabel), but could not confirm the field changed.",
            failedMessage: "I could not focus \(draft.fieldLabel) well enough to fill it."
        )

        pendingVisualTextFill = nil
        pendingBatchTextFill = nil
        pendingActionPlan = nil
    }

    private func visibleStrings(from root: AXUIElement) -> [String] {
        var strings: [String] = []
        var visited = 0
        collectVisibleStrings(from: root, into: &strings, depth: 0, visited: &visited)
        return strings
    }

    private func collectVisibleStrings(from element: AXUIElement, into strings: inout [String], depth: Int, visited: inout Int) {
        guard depth <= 12, visited < 5_000 else { return }
        visited += 1

        let attributes = [
            kAXTitleAttribute,
            kAXValueAttribute,
            kAXDescriptionAttribute,
            kAXPlaceholderValueAttribute,
            kAXHelpAttribute,
            kAXIdentifierAttribute,
            kAXValueDescriptionAttribute
        ]

        for attribute in attributes {
            if let value = accessibilityReader.stringAttribute(element, attribute as CFString) {
                strings.append(value)
            }
        }

        for child in accessibilityReader.children(of: element) {
            collectVisibleStrings(from: child, into: &strings, depth: depth + 1, visited: &visited)
        }
    }

    private func bestField(in root: AXUIElement, matching targetLabel: String) -> FieldCandidate? {
        let normalizedTarget = normalizedFieldText(targetLabel)
        guard normalizedTarget.isEmpty == false else { return nil }

        var candidates: [FieldCandidate] = []
        var visited = 0
        collectFields(from: root, matching: normalizedTarget, into: &candidates, depth: 0, visited: &visited)
        return candidates
            .filter { $0.score > 0 }
            .sorted {
                if $0.score == $1.score {
                    return ($0.frame?.minY ?? .greatestFiniteMagnitude) < ($1.frame?.minY ?? .greatestFiniteMagnitude)
                }
                return $0.score > $1.score
            }
            .first
    }

    private func bestVisualField(matching targetLabel: String) -> VisualFieldCandidate? {
        guard let result = lastOCRResult else { return nil }

        let normalizedTarget = normalizedFieldText(targetLabel)
        guard normalizedTarget.isEmpty == false else { return nil }

        let candidates = result.observations.compactMap { observation -> VisualFieldCandidate? in
            let normalizedText = normalizedFieldText(observation.text)
            let compactText = normalizedText.replacingOccurrences(of: " ", with: "")
            let compactTarget = normalizedTarget.replacingOccurrences(of: " ", with: "")

            var score = 0
            if normalizedText == normalizedTarget || compactText == compactTarget {
                score += 95
            } else if FormFillPolicy.labelsMatch(observation.text, requestedLabel: normalizedTarget) {
                score += 70
            } else if normalizedText.contains(normalizedTarget) || compactText.contains(compactTarget) {
                score += 65
            } else if normalizedTarget.contains(normalizedText), FormFillPolicy.isGenericLabel(normalizedText) == false {
                score += 35
            }

            guard score > 0 else { return nil }

            return VisualFieldCandidate(
                label: observation.text,
                frame: visualFieldFrame(for: observation.boundingBox, imageSize: result.imageSize),
                score: score
            )
        }

        return candidates
            .sorted {
                if $0.score == $1.score {
                    return $0.frame.minY < $1.frame.minY
                }
                return $0.score > $1.score
            }
            .first
    }

    private func bestVisualRowValueField(matching targetLabel: String) -> VisualFieldCandidate? {
        guard let result = lastOCRResult else { return nil }

        let normalizedTarget = normalizedFieldText(targetLabel)
        guard normalizedTarget.isEmpty == false else { return nil }

        let compactTarget = normalizedTarget.replacingOccurrences(of: " ", with: "")
        let labelObservation = result.observations
            .map { observation -> (observation: RecognizedTextObservation, score: Int) in
                let normalizedText = normalizedFieldText(observation.text)
                let compactText = normalizedText.replacingOccurrences(of: " ", with: "")
                var score = 0
                if normalizedText == normalizedTarget || compactText == compactTarget {
                    score = 100
                } else if FormFillPolicy.labelsMatch(observation.text, requestedLabel: normalizedTarget) {
                    score = 85
                } else if normalizedText.contains(normalizedTarget) || compactText.contains(compactTarget) {
                    score = 70
                } else if normalizedTarget.contains(normalizedText), FormFillPolicy.isGenericLabel(normalizedText) == false {
                    score = 40
                }
                return (observation, score)
            }
            .filter { $0.score > 0 }
            .sorted { $0.score > $1.score }
            .first?
            .observation

        guard let labelObservation else {
            return nil
        }

        let labelBox = labelObservation.boundingBox
        let rowTolerance = max(0.012, labelBox.height * 0.9)
        let valueObservation = result.observations
            .filter { observation in
                observation.boundingBox.minX > labelBox.maxX
                    && abs(observation.boundingBox.midY - labelBox.midY) <= rowTolerance
            }
            .sorted { $0.boundingBox.minX < $1.boundingBox.minX }
            .first

        if let valueObservation {
            return VisualFieldCandidate(
                label: "\(labelObservation.text) value",
                frame: visualFieldFrame(for: valueObservation.boundingBox, imageSize: result.imageSize),
                score: 95
            )
        }

        let labelFrame = screenFrame(for: labelBox, imageSize: result.imageSize)
        let frame = CGRect(
            x: labelFrame.maxX + 80,
            y: labelFrame.minY - 8,
            width: 360,
            height: max(36, labelFrame.height + 16)
        )
        return VisualFieldCandidate(
            label: "\(labelObservation.text) value",
            frame: frame,
            score: 45
        )
    }

    private func visualFieldFrame(for normalizedBoundingBox: CGRect, imageSize: CGSize) -> CGRect {
        let textFrame = screenFrame(for: normalizedBoundingBox, imageSize: imageSize)
        return CGRect(
            x: textFrame.minX - 10,
            y: textFrame.minY - 8,
            width: max(160, textFrame.width + 190),
            height: max(36, textFrame.height + 16)
        )
    }

    private func screenFrame(for normalizedBoundingBox: CGRect, imageSize: CGSize) -> CGRect {
        let screenFrame = NSScreen.main?.frame ?? CGRect(origin: .zero, size: imageSize)
        let x = screenFrame.minX + normalizedBoundingBox.minX * screenFrame.width
        let y = screenFrame.minY + (1 - normalizedBoundingBox.maxY) * screenFrame.height
        let width = max(8, normalizedBoundingBox.width * screenFrame.width)
        let height = max(8, normalizedBoundingBox.height * screenFrame.height)

        return CGRect(x: x, y: y, width: width, height: height)
            .insetBy(dx: -24, dy: -10)
    }

    private func collectFields(from element: AXUIElement, matching normalizedTarget: String, into candidates: inout [FieldCandidate], depth: Int, visited: inout Int) {
        guard depth <= 12, visited < 5_000 else { return }
        visited += 1

        let role = accessibilityReader.stringAttribute(element, kAXRoleAttribute as CFString) ?? ""
        if isEditableRole(role) {
            let labels = fieldLabelCandidates(for: element)
            let label = FormFillPolicy.firstUsableLabel(from: labels) ?? labels.compactMap { $0 }.first ?? "\(normalizedTarget.capitalized) field"
            let score = targetFieldScore(labels: labels, normalizedTarget: normalizedTarget)
            if score > 0 {
                candidates.append(FieldCandidate(
                    element: element,
                    label: label,
                    frame: accessibilityReader.frame(of: element),
                    score: score
                ))
            }
        }

        for child in accessibilityReader.children(of: element) {
            collectFields(from: child, matching: normalizedTarget, into: &candidates, depth: depth + 1, visited: &visited)
        }
    }

    private func targetFieldScore(labels: [String?], normalizedTarget: String) -> Int {
        guard FormFillPolicy.isSensitiveLabel(normalizedTarget) == false else { return 0 }

        let normalizedLabels = labels
            .compactMap { $0 }
            .map(normalizedFieldText)
            .filter { $0.isEmpty == false }

        let compactTarget = normalizedTarget.replacingOccurrences(of: " ", with: "")
        let allowNavigationLocation = FormFillPolicy.isNavigationLocationTarget(normalizedTarget)
        var score = 0

        for label in normalizedLabels {
            guard FormFillPolicy.isSensitiveLabel(label) == false else { continue }
            if FormFillPolicy.isNavigationLocationLabel(label), allowNavigationLocation == false {
                score -= 140
                continue
            }

            let compactLabel = label.replacingOccurrences(of: " ", with: "")
            if label == normalizedTarget || compactLabel == compactTarget {
                score += 95
            } else if FormFillPolicy.labelsMatch(label, requestedLabel: normalizedTarget) {
                score += 70
            } else if label.contains(normalizedTarget) || compactLabel.contains(compactTarget) {
                score += 65
            } else if normalizedTarget.contains(label), FormFillPolicy.isGenericLabel(label) == false {
                score += 35
            }

            if FormFillPolicy.isGenericLabel(label) {
                score -= 25
            }
        }

        return score
    }

    private func isEditableRole(_ role: String) -> Bool {
        role == (kAXTextFieldRole as String)
            || role == (kAXTextAreaRole as String)
            || role == (kAXComboBoxRole as String)
    }

    private func fieldLabelCandidates(for element: AXUIElement) -> [String?] {
        [
            accessibilityReader.stringAttribute(element, kAXTitleAttribute as CFString),
            accessibilityReader.stringAttribute(element, kAXPlaceholderValueAttribute as CFString),
            accessibilityReader.stringAttribute(element, kAXDescriptionAttribute as CFString),
            accessibilityReader.stringAttribute(element, kAXHelpAttribute as CFString),
            accessibilityReader.stringAttribute(element, kAXIdentifierAttribute as CFString),
            accessibilityReader.stringAttribute(element, kAXValueDescriptionAttribute as CFString),
            accessibilityReader.stringAttribute(element, kAXValueAttribute as CFString)
        ]
    }

    private func normalizedFieldText(_ value: String) -> String {
        value
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "-", with: " ")
    }

    private func record(result: AgentResult, appName: String?) {
        captureStatus.state = .idle
        captureStatus.captureCount += result.capturedScreen == nil ? 0 : 1
        captureStatus.lastCapturedAt = result.capturedScreen == nil ? captureStatus.lastCapturedAt : Date()
        captureStatus.lastCaptureSize = result.capturedScreen?.sizeLabel ?? captureStatus.lastCaptureSize
        persistAppState()

        switch result.provider {
        case .localFallback:
            captureStatus.intelligenceMode = .localFallback
        case .openAI(let model):
            captureStatus.intelligenceMode = .openAI(model: model)
        }

        if let screen = result.capturedScreen {
            diagnostic(.info, subsystem: "capture", event: "captured", message: "Screen captured", metadata: ["size": screen.sizeLabel])
            log(.screenCapture, summary: "Captured screen for user request", appName: appName, metadata: ["size": screen.sizeLabel])
        }

        diagnostic(.info, subsystem: "ai", event: "response", message: "Screen request answered", metadata: ["provider": providerLabel(result.provider)])
        log(.aiRequest, summary: "Answered screen request", appName: appName, provider: providerLabel(result.provider))
    }

    private func runBusy(_ operation: () async -> Void) async {
        isBusy = true
        defer { isBusy = false }
        await operation()
        refreshPermissions()
    }

    private static let activeChatSessionDefaultsKey = "activeChatSessionID"

    private static func emptyChatMessages() -> [ChatMessage] {
        [
            ChatMessage(role: .assistant, text: "Nwaboi is standing by.")
        ]
    }

    private func loadChatHistory() {
        do {
            let loadedSessions = try chatHistoryStore.load()
            if loadedSessions.isEmpty {
                let session = ChatSession(title: "New chat", messages: messages.isEmpty ? Self.emptyChatMessages() : messages)
                chatSessions = [session]
                activeChatSessionID = session.id
                messages = session.messages
                persistChatHistory()
                return
            }

            chatSessions = loadedSessions
            let savedActiveID = UserDefaults.standard.string(forKey: Self.activeChatSessionDefaultsKey).flatMap(UUID.init(uuidString:))
            let selectedSession = savedActiveID.flatMap { id in
                loadedSessions.first { $0.id == id }
            } ?? loadedSessions.first

            activeChatSessionID = selectedSession?.id
            messages = selectedSession?.messages.isEmpty == false ? selectedSession?.messages ?? Self.emptyChatMessages() : Self.emptyChatMessages()
        } catch {
            diagnostic(.warning, subsystem: "chat", event: "history.load_failed", message: error.localizedDescription)
            let session = ChatSession(title: "New chat", messages: messages.isEmpty ? Self.emptyChatMessages() : messages)
            chatSessions = [session]
            activeChatSessionID = session.id
            messages = session.messages
        }
    }

    private func saveCurrentChatSession() {
        let now = Date()
        let sessionID = activeChatSessionID ?? UUID()
        var session = chatSessions.first(where: { $0.id == sessionID }) ?? ChatSession(
            id: sessionID,
            title: title(for: messages),
            createdAt: now,
            updatedAt: now,
            messages: messages
        )
        session.title = title(for: messages)
        session.updatedAt = now
        session.messages = messages
        activeChatSessionID = session.id
        upsertChatSession(session)
        persistChatHistory()
    }

    private func upsertChatSession(_ session: ChatSession) {
        if let index = chatSessions.firstIndex(where: { $0.id == session.id }) {
            chatSessions[index] = session
        } else {
            chatSessions.insert(session, at: 0)
        }

        chatSessions.sort { $0.updatedAt > $1.updatedAt }
        UserDefaults.standard.set(session.id.uuidString, forKey: Self.activeChatSessionDefaultsKey)
    }

    private func persistChatHistory() {
        do {
            try chatHistoryStore.save(chatSessions)
        } catch {
            diagnostic(.warning, subsystem: "chat", event: "history.save_failed", message: error.localizedDescription)
        }
    }

    private func title(for messages: [ChatMessage]) -> String {
        guard let firstUserMessage = messages.first(where: { $0.role == .user })?.text
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines),
              firstUserMessage.isEmpty == false
        else {
            return "New chat"
        }

        if firstUserMessage.count <= 44 {
            return firstUserMessage
        }

        return "\(firstUserMessage.prefix(44))..."
    }

    private func appendUser(_ text: String) {
        messages.append(ChatMessage(role: .user, text: text))
        saveCurrentChatSession()
    }

    @discardableResult
    fileprivate func appendAssistant(_ text: String) -> UUID {
        let message = ChatMessage(role: .assistant, text: text)
        messages.append(message)
        saveCurrentChatSession()
        return message.id
    }

    fileprivate func replaceAssistant(id: UUID, text: String) {
        guard let index = messages.firstIndex(where: { $0.id == id && $0.role == .assistant }) else {
            return
        }

        var updatedMessages = messages
        updatedMessages[index].text = text
        messages = updatedMessages
        saveCurrentChatSession()
    }

    private func providerLabel(_ provider: AgentProvider) -> String {
        switch provider {
        case .localFallback:
            return "local fallback"
        case .openAI(let model):
            return model
        }
    }

    private func beginSessionHealth() {
        do {
            let previous = try sessionHealthStore.beginSession()
            guard let previous else {
                sessionHealthSummary = "Session health: first recorded launch"
                return
            }

            if previous.exitedCleanly {
                sessionHealthSummary = "Session health: previous launch closed cleanly"
                diagnostic(.info, subsystem: "app", event: "session.previous_clean", message: "Previous session closed cleanly", metadata: [
                    "previousSession": previous.sessionID.uuidString
                ])
            } else {
                sessionHealthSummary = "Session health: previous launch may have crashed or been force quit"
                diagnostic(.warning, subsystem: "app", event: "session.previous_interrupted", message: "Previous session did not record a clean shutdown", metadata: [
                    "previousSession": previous.sessionID.uuidString,
                    "lastHeartbeatAt": previous.lastHeartbeatAt.ISO8601Format()
                ])
            }
        } catch {
            sessionHealthSummary = "Session health: unavailable"
            diagnostic(.warning, subsystem: "app", event: "session.begin.failed", message: error.localizedDescription)
        }
    }

    private func formFillerExtensionIsApproved() -> Bool {
        PluginApprovalPolicy.formFillerIsApproved(approvedPluginIDs: approvedPluginIDs)
    }

    private func rejectUnapprovedFormFiller(action: String) {
        diagnostic(.warning, subsystem: "plugin", event: "form_filler.unapproved", message: "Form Filler extension is not approved", metadata: [
            "action": action,
            "plugin": PluginApprovalPolicy.formFillerPluginID
        ])
        log(.error, summary: "Blocked unapproved Form Filler extension", appName: activeApplicationTracker.targetApplicationName, metadata: [
            "action": action,
            "plugin": PluginApprovalPolicy.formFillerPluginID
        ])
        appendAssistant("Approve the Form Filler extension in Settings before previewing or applying form fills.")
    }

    private func reloadPluginApprovals() {
        do {
            try pluginApprovalStore.prune(to: loadedPlugins)
            approvedPluginIDs = try pluginApprovalStore.approvedPluginIDs(for: loadedPlugins)
            diagnostic(.info, subsystem: "plugin", event: "approvals.load", message: "Plugin approvals loaded", metadata: [
                "approved": "\(approvedPluginIDs.count)",
                "discovered": "\(loadedPlugins.count)"
            ])
        } catch {
            approvedPluginIDs = []
            diagnostic(.warning, subsystem: "plugin", event: "approvals.load.failed", message: error.localizedDescription)
        }
    }

    private func loadPersistedAppState() {
        do {
            let state = try appStateStore.load()
            captureStatus.captureCount = state.captureCount
            captureStatus.lastCapturedAt = state.lastCapturedAt
            captureStatus.lastCaptureSize = state.lastCaptureSize
            diagnostic(.info, subsystem: "app", event: "state.load", message: "Application state loaded", metadata: [
                "captures": "\(state.captureCount)",
                "hasLastCapture": state.lastCapturedAt == nil ? "false" : "true"
            ])
        } catch {
            diagnostic(.warning, subsystem: "app", event: "state.load.failed", message: error.localizedDescription)
        }
    }

    private func persistAppState() {
        do {
            try appStateStore.save(PersistedAppState(
                captureCount: captureStatus.captureCount,
                lastCapturedAt: captureStatus.lastCapturedAt,
                lastCaptureSize: captureStatus.lastCaptureSize
            ))
        } catch {
            diagnostic(.warning, subsystem: "app", event: "state.save.failed", message: error.localizedDescription)
        }
    }

    private func log(
        _ kind: AuditLogEntry.Kind,
        summary: String,
        appName: String?,
        provider: String? = nil,
        metadata: [String: String] = [:]
    ) {
        do {
            let entry = try auditLogStore.append(AuditLogEntry(
                kind: kind,
                summary: summary,
                appName: appName,
                provider: provider,
                metadata: metadata
            ))
            auditEntries.insert(entry, at: 0)
            if auditEntries.count > 8 {
                auditEntries = Array(auditEntries.prefix(8))
            }
        } catch {
            messages.append(ChatMessage(role: .assistant, text: "Audit log write failed: \(error.localizedDescription)"))
        }
    }

    private func diagnostic(
        _ level: DiagnosticsLogEntry.Level,
        subsystem: String,
        event: String,
        message: String,
        metadata: [String: String] = [:]
    ) {
        do {
            try diagnosticsLogStore.append(DiagnosticsLogEntry(
                level: level,
                subsystem: subsystem,
                event: event,
                message: message,
                metadata: metadata
            ))
        } catch {
            messages.append(ChatMessage(role: .assistant, text: "Diagnostics log write failed: \(error.localizedDescription)"))
        }
    }

    private func aiConnectionFailureStatus(for error: Error) -> String {
        let message = error.localizedDescription
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let lowercased = message.lowercased()

        if lowercased.contains("incorrect api key") || lowercased.contains("invalid api key") {
            return "AI connection: invalid API key"
        }

        if lowercased.contains("insufficient_quota") || lowercased.contains("quota") {
            return "AI connection: quota unavailable"
        }

        if lowercased.contains("rate limit") || lowercased.contains("rate_limit") {
            return "AI connection: rate limited"
        }

        if lowercased.contains("model") && lowercased.contains("does not exist") {
            return "AI connection: model unavailable"
        }

        if lowercased.contains("model") && lowercased.contains("access") {
            return "AI connection: model access denied"
        }

        guard message.isEmpty == false else {
            return "AI connection: failed"
        }

        return "AI connection: \(message.prefix(96))"
    }

    private func supportUploadEndpointURL() -> URL? {
        let trimmed = settingsForm.supportUploadEndpoint.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.isEmpty == false,
              let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              let host = url.host,
              host.isEmpty == false
        else {
            return nil
        }

        if scheme == "https" {
            return url
        }

        if scheme == "http", ["localhost", "127.0.0.1", "::1"].contains(host) {
            return url
        }

        return nil
    }

    private func reloadAuditLog() {
        auditEntries = (try? auditLogStore.loadRecent(limit: 8)) ?? []
    }

    private func pruneAuditLog() {
        do {
            try auditLogStore.prune(policy: .default)
        } catch {
            messages.append(ChatMessage(role: .assistant, text: "Audit log pruning failed: \(error.localizedDescription)"))
        }
    }

    private func pruneDiagnosticsLog() {
        do {
            try diagnosticsLogStore.prune(policy: .default)
        } catch {
            messages.append(ChatMessage(role: .assistant, text: "Diagnostics log pruning failed: \(error.localizedDescription)"))
        }
    }
}
