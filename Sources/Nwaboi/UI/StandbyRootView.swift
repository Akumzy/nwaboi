import AppKit
import NwaboiCore
import SwiftUI

struct StandbyRootView: View {
    @ObservedObject var model: AppModel
    @State private var isShowingSettings = false

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            permissionStrip
            if model.permissions.screenCaptureAllowed == false || model.permissions.accessibilityAllowed == false {
                Divider()
                permissionRecoveryStrip
            }
            Divider()
            captureStrip
            Divider()
            auditStrip
            Divider()
            messageList
            if let actionPlan = model.pendingActionPlan {
                Divider()
                ActionPlanPreview(plan: actionPlan, apply: model.applyPendingActionPlan, cancel: model.cancelFormFill)
            }
            if let formPlan = model.formPlan {
                Divider()
                FormPlanPreview(plan: formPlan)
            }
            Divider()
            composer
        }
        .frame(minWidth: 430, idealWidth: 430, minHeight: 640, idealHeight: 640)
        .background(.regularMaterial)
        .sheet(isPresented: $isShowingSettings) {
            SettingsSheet(model: model)
        }
        .onChange(of: model.settingsPresentationRequest) { _, _ in
            isShowingSettings = true
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "sparkles")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.teal)

            VStack(alignment: .leading, spacing: 2) {
                Text("Nwaboi")
                    .font(.headline)
                Text("\(model.activeChatTitle) · \(model.targetApplicationName)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            Button {
                Task { await model.readScreen() }
            } label: {
                Image(systemName: "eye")
            }
            .help("Read screen")
            .disabled(model.isBusy)

            Button {
                model.previewFormFill()
            } label: {
                Image(systemName: "square.and.pencil")
            }
            .help(model.formFillerIsApproved ? "Preview form fill" : "Approve Form Filler in Settings")
            .disabled(model.isBusy)

            chatMenu
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var chatMenu: some View {
        Menu {
            Button {
                model.startNewChat()
            } label: {
                Label("New Chat", systemImage: "plus.message")
            }

            Menu {
                if model.chatSessions.isEmpty {
                    Text("No previous chats")
                } else {
                    ForEach(model.chatSessions) { session in
                        Button {
                            model.openChatSession(id: session.id)
                        } label: {
                            Label(session.menuTitle, systemImage: session.id == model.activeChatSessionID ? "checkmark.message" : "message")
                        }
                    }
                }
            } label: {
                Label("Chat History", systemImage: "clock.arrow.circlepath")
            }

            Divider()

            Button {
                model.exportThread()
            } label: {
                Label("Export Thread", systemImage: "square.and.arrow.up")
            }

            Button {
                model.requestSettingsPresentation()
            } label: {
                Label("Settings", systemImage: "gearshape")
            }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .help("Chat menu")
    }

    private var permissionStrip: some View {
        HStack(spacing: 8) {
            PermissionBadge(
                title: "Screen",
                isGranted: model.permissions.screenCaptureAllowed,
                request: model.requestScreenCapturePermission
            )

            PermissionBadge(
                title: "Control",
                isGranted: model.permissions.accessibilityAllowed,
                request: model.requestAccessibilityPermission
            )

            Spacer()

            Label("\(model.approvedPluginIDs.count)/\(model.loadedPlugins.count) active", systemImage: "shippingbox")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private var permissionRecoveryStrip: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Permissions need attention", systemImage: "lock.open.trianglebadge.exclamationmark")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.orange)

            Text("Grant access in System Settings, then quit and reopen Nwaboi if the toggle is already on but the badge still shows missing.")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                if model.permissions.screenCaptureAllowed == false {
                    Button("Screen Settings") {
                        model.openScreenCaptureSettings()
                    }
                    .buttonStyle(.bordered)
                }

                if model.permissions.accessibilityAllowed == false {
                    Button("Control Settings") {
                        model.openAccessibilitySettings()
                    }
                    .buttonStyle(.bordered)
                }

                Button("Refresh") {
                    model.refreshPermissions()
                }
                .buttonStyle(.bordered)

                Button("Repair Stale Grant") {
                    model.repairStalePermissionsAndQuit()
                }
                .buttonStyle(.bordered)
                .help("Reset Nwaboi's macOS privacy grants, open Privacy settings, and quit")

                Spacer()
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private var captureStrip: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                Label(model.captureStatus.stateLabel, systemImage: captureIcon)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(captureColor)

                Spacer()

                Text(model.captureStatus.modeLabel)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            HStack(spacing: 12) {
                Text(captureDetail)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                Spacer()

                Text("\(model.captureStatus.captureCount) capture\(model.captureStatus.captureCount == 1 ? "" : "s")")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private var captureIcon: String {
        switch model.captureStatus.state {
        case .idle:
            return "eye.slash"
        case .capturing:
            return "eye"
        case .failed:
            return "exclamationmark.triangle"
        }
    }

    private var captureColor: Color {
        switch model.captureStatus.state {
        case .idle:
            return .secondary
        case .capturing:
            return .teal
        case .failed:
            return .orange
        }
    }

    private var captureDetail: String {
        if case .failed(let message) = model.captureStatus.state {
            return message
        }

        guard let date = model.captureStatus.lastCapturedAt else {
            return "No screen capture has run in this session."
        }

        let size = model.captureStatus.lastCaptureSize ?? "unknown size"
        return "Last read \(date.formatted(date: .omitted, time: .shortened)) · \(size)"
    }

    private var messageList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    ForEach(model.messages) { message in
                        MessageBubble(message: message)
                    }

                    Color.clear
                        .frame(height: 1)
                        .id("message-bottom")
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .onAppear {
                scrollToLatestMessage(proxy)
            }
            .onChange(of: messageScrollToken) { _, _ in
                scrollToLatestMessage(proxy)
            }
        }
    }

    private var messageScrollToken: String {
        model.messages
            .map { "\($0.id.uuidString):\($0.text.count)" }
            .joined(separator: "|")
    }

    private func scrollToLatestMessage(_ proxy: ScrollViewProxy) {
        DispatchQueue.main.async {
            withAnimation(.easeOut(duration: 0.18)) {
                proxy.scrollTo("message-bottom", anchor: .bottom)
            }
        }
    }

    private var auditStrip: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Recent Activity", systemImage: "clock.arrow.circlepath")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("audit log")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            if model.auditEntries.isEmpty {
                Text("No recorded activity yet.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(model.auditEntries.prefix(3)) { entry in
                        AuditEntryRow(entry: entry)
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private var composer: some View {
        HStack(alignment: .bottom, spacing: 10) {
            ZStack(alignment: .topLeading) {
                PromptEditor(text: $model.prompt) {
                    Task { await model.sendPrompt() }
                }
                .frame(minHeight: 38, maxHeight: 96)

                if model.prompt.isEmpty {
                    Text("Ask Nwaboi")
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .allowsHitTesting(false)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.thinMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 8))

            Button {
                Task { await model.sendPrompt() }
            } label: {
                Image(systemName: model.isBusy ? "hourglass" : "arrow.up")
                    .frame(width: 30, height: 30)
            }
            .buttonStyle(.borderedProminent)
            .disabled(model.isBusy || model.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(14)
    }
}

private struct PromptEditor: NSViewRepresentable {
    @Binding var text: String
    let submit: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text, submit: submit)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = false
        scrollView.hasHorizontalScroller = false

        let textView = NSTextView()
        textView.delegate = context.coordinator
        textView.drawsBackground = false
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.font = .systemFont(ofSize: NSFont.systemFontSize)
        textView.textColor = .labelColor
        textView.insertionPointColor = .labelColor
        textView.textContainerInset = NSSize(width: 0, height: 2)
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(width: scrollView.contentSize.width, height: .greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.string = text
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false

        context.coordinator.textView = textView
        scrollView.documentView = textView
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = context.coordinator.textView,
              textView.string != text
        else {
            return
        }

        textView.string = text
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        @Binding private var text: String
        private let submit: () -> Void
        weak var textView: NSTextView?

        init(text: Binding<String>, submit: @escaping () -> Void) {
            _text = text
            self.submit = submit
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            text = textView.string
        }

        func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            guard commandSelector == #selector(NSResponder.insertNewline(_:)) else {
                return false
            }

            if NSEvent.modifierFlags.contains(.shift) {
                textView.insertNewline(nil)
            } else {
                submit()
            }
            return true
        }
    }
}

private struct SettingsSheet: View {
    @ObservedObject var model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Settings")
                        .font(.headline)
                    Text("Stored locally. API key is saved in Keychain.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                }
                .buttonStyle(.borderless)
            }
            .padding(16)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    settingsSection("AI") {
                        SecureField("OpenAI API key", text: $model.settingsForm.openAIAPIKey)
                            .textFieldStyle(.roundedBorder)

                        TextField("Model", text: $model.settingsForm.openAIModel)
                            .textFieldStyle(.roundedBorder)

                        TextField("Computer control model", text: $model.settingsForm.openAIComputerModel)
                            .textFieldStyle(.roundedBorder)

                        HStack(spacing: 10) {
                            Text(model.aiConnectionStatus)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)

                            Spacer()

                            Button {
                                Task { await model.testAIConnection() }
                            } label: {
                                Label(model.isTestingAIConnection ? "Testing" : "Test AI", systemImage: model.isTestingAIConnection ? "hourglass" : "bolt.horizontal")
                            }
                            .buttonStyle(.bordered)
                            .disabled(model.isTestingAIConnection)
                        }
                    }

                    settingsSection("Profile") {
                        field("Full name", text: $model.settingsForm.fullName)
                        HStack {
                            field("First name", text: $model.settingsForm.firstName)
                            field("Last name", text: $model.settingsForm.lastName)
                        }
                        field("Email", text: $model.settingsForm.email)
                        field("Phone", text: $model.settingsForm.phone)
                        field("Company", text: $model.settingsForm.company)
                        field("Website", text: $model.settingsForm.website)
                        field("Address", text: $model.settingsForm.address)
                        HStack {
                            field("City", text: $model.settingsForm.city)
                            field("State", text: $model.settingsForm.state)
                        }
                        HStack {
                            field("Country", text: $model.settingsForm.country)
                            field("Postal code", text: $model.settingsForm.postalCode)
                        }
                    }

                    settingsSection("Privacy") {
                        Text(model.auditRetentionSummary)
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        Text(model.sessionHealthSummary)
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        Text(model.supportBundleStatus)
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        TextField("Support upload endpoint", text: $model.settingsForm.supportUploadEndpoint)
                            .textFieldStyle(.roundedBorder)

                        HStack(spacing: 8) {
                            Button {
                                model.exportSupportBundle()
                            } label: {
                                Label("Export Support Bundle", systemImage: "square.and.arrow.up")
                            }

                            Button {
                                Task { await model.uploadSupportBundle() }
                            } label: {
                                Label(model.isUploadingSupportBundle ? "Uploading" : "Upload Support Bundle", systemImage: model.isUploadingSupportBundle ? "hourglass" : "icloud.and.arrow.up")
                            }
                            .disabled(model.isUploadingSupportBundle)
                        }

                        Button {
                            model.clearAuditLog()
                        } label: {
                            Label("Clear Audit Log", systemImage: "trash")
                        }
                        .buttonStyle(.bordered)
                        .foregroundStyle(.red)

                        Button(role: .destructive) {
                            model.clearDiagnosticsLog()
                        } label: {
                            Label("Clear Diagnostics Log", systemImage: "trash")
                        }

                        Button(role: .destructive) {
                            model.clearLocalData()
                        } label: {
                            Label("Clear Local App Data", systemImage: "trash.slash")
                        }

                        Text("Clears profile fields, support upload endpoint, capture metadata, activity logs, diagnostics, session health, and extension approvals. API key and macOS permissions are not changed.")
                            .font(.caption2)
                            .foregroundStyle(.secondary)

                        Text("Support bundles include redacted diagnostics, session health, capture metadata, extension approvals, audit log, and recent Nwaboi crash reports. Upload sends only the zipped support bundle to the configured endpoint.")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }

                    settingsSection("Extensions") {
                        PluginReviewList(
                            plugins: model.loadedPlugins,
                            rejectedPlugins: model.rejectedPlugins,
                            approvedPluginIDs: model.approvedPluginIDs,
                            trustMode: model.pluginTrustMode,
                            trustedPublishers: model.trustedPluginPublishers,
                            approve: model.approvePlugin,
                            revoke: model.revokePlugin
                        )
                    }
                }
                .padding(16)
            }

            Divider()

            HStack {
                Text("\(model.settingsForm.configuredProfileFieldCount) profile field\(model.settingsForm.configuredProfileFieldCount == 1 ? "" : "s") configured")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Spacer()

                Button("Cancel") {
                    model.reloadSettingsForm()
                    dismiss()
                }

                Button("Save") {
                    model.saveSettings()
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(16)
        }
        .frame(width: 520, height: 620)
    }

    private func settingsSection<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.subheadline.weight(.semibold))
            content()
        }
    }

    private func field(_ title: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            TextField(title, text: text)
                .textFieldStyle(.roundedBorder)
        }
    }
}

private struct AuditEntryRow: View {
    let entry: AuditLogEntry

    var body: some View {
        HStack(spacing: 8) {
            Text(entry.kind.displayName)
                .font(.caption2.weight(.semibold))
                .frame(width: 58, alignment: .leading)
                .foregroundStyle(.teal)

            Text(entry.summary)
                .font(.caption2)
                .foregroundStyle(.primary)
                .lineLimit(1)

            Spacer(minLength: 4)

            Text(entry.timestamp.formatted(date: .omitted, time: .shortened))
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }
}

private struct PluginReviewList: View {
    let plugins: [PluginManifest]
    let rejectedPlugins: [RejectedPluginManifest]
    let approvedPluginIDs: Set<String>
    let trustMode: PluginTrustMode
    let trustedPublishers: [TrustedPluginPublisher]
    let approve: (PluginManifest) -> Void
    let revoke: (PluginManifest) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if plugins.isEmpty && rejectedPlugins.isEmpty {
                Text("No extensions loaded.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if plugins.isEmpty == false {
                ForEach(plugins) { plugin in
                    PluginReviewCard(
                        plugin: plugin,
                        isApproved: approvedPluginIDs.contains(plugin.id),
                        trustStatus: PluginTrustPolicy.assess(plugin, mode: trustMode, isBundled: true, trustedPublishers: trustedPublishers),
                        approve: approve,
                        revoke: revoke
                    )
                }
            }

            if rejectedPlugins.isEmpty == false {
                VStack(alignment: .leading, spacing: 8) {
                    Label("Rejected manifests", systemImage: "exclamationmark.triangle")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.orange)

                    ForEach(rejectedPlugins) { rejected in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(URL(fileURLWithPath: rejected.manifestPath).lastPathComponent)
                                .font(.caption.weight(.semibold))
                            Text(rejected.manifestPath)
                                .font(.caption2.monospaced())
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            Text(rejected.reason)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        .padding(10)
                        .background(.thinMaterial)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                }
            }
        }
    }
}

private struct PluginReviewCard: View {
    let plugin: PluginManifest
    let isApproved: Bool
    let trustStatus: PluginTrustStatus
    let approve: (PluginManifest) -> Void
    let revoke: (PluginManifest) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(plugin.name)
                        .font(.subheadline.weight(.semibold))
                    Text("\(plugin.id) · \(plugin.version)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Text(statusLabel)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(statusColor)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(.thinMaterial)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }

            HStack(spacing: 8) {
                Text("API \(plugin.apiVersion)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)

                Text(trustStatus.displayName)
                    .font(.caption2)
                    .foregroundStyle(trustColor)

                Text(plugin.tools.contains(where: \.requiresConfirmation) ? "Confirmation gated" : "Read-only tools")
                    .font(.caption2)
                    .foregroundStyle(.secondary)

                Text("Fingerprint \(plugin.shortFingerprint)")
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)

                Spacer()

                if isApproved {
                    Button(role: .destructive) {
                        revoke(plugin)
                    } label: {
                        Label("Revoke", systemImage: "xmark.shield")
                    }
                    .buttonStyle(.bordered)
                } else {
                    Button {
                        approve(plugin)
                    } label: {
                        Label("Approve", systemImage: "checkmark.shield")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(trustStatus.isApprovable == false)
                }
            }

            Text(trustStatus.reviewDescription)
                .font(.caption2)
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 6) {
                ForEach(plugin.permissions, id: \.rawValue) { permission in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Image(systemName: permission.isSensitive ? "exclamationmark.shield" : "checkmark.shield")
                            .font(.caption)
                            .foregroundStyle(permission.isSensitive ? .orange : .green)
                            .frame(width: 16)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(permission.displayName)
                                .font(.caption.weight(.semibold))
                            Text(permission.reviewDescription)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }

            Text("\(plugin.tools.count) tool\(plugin.tools.count == 1 ? "" : "s") declared. External plugin code is not executed in this build.")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(12)
        .background(.thinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private var statusLabel: String {
        if trustStatus.isApprovable == false {
            return "blocked"
        }

        return isApproved ? "active" : "needs approval"
    }

    private var statusColor: Color {
        if trustStatus.isApprovable == false {
            return .red
        }

        return isApproved ? .green : .orange
    }

    private var trustColor: Color {
        trustStatus.isApprovable ? .secondary : .orange
    }
}

private struct PermissionBadge: View {
    let title: String
    let isGranted: Bool
    let request: () -> Void

    var body: some View {
        Button(action: request) {
            Label(title, systemImage: isGranted ? "checkmark.circle.fill" : "exclamationmark.circle")
                .font(.caption)
                .foregroundStyle(isGranted ? .green : .orange)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(.thinMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
    }
}

private struct MessageBubble: View {
    let message: ChatMessage

    var body: some View {
        renderedText
            .font(.callout)
            .textSelection(.enabled)
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .frame(maxWidth: 340, alignment: .leading)
            .background(backgroundStyle)
            .foregroundStyle(message.role == .user ? .white : .primary)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .frame(maxWidth: .infinity, alignment: message.role == .user ? .trailing : .leading)
    }

    private var backgroundStyle: some ShapeStyle {
        message.role == .user ? AnyShapeStyle(Color.teal) : AnyShapeStyle(.thinMaterial)
    }

    private var renderedText: Text {
        switch message.role {
        case .user:
            return Text(message.text)
        case .assistant:
            return Text(SafeMarkdown.attributedString(from: message.text))
        }
    }
}

private struct ActionPlanPreview: View {
    let plan: ActionPlan
    let apply: () -> Void
    let cancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(plan.title, systemImage: "checklist")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Button(action: cancel) {
                    Image(systemName: "xmark")
                }
                .buttonStyle(.borderless)
            }

            HStack(spacing: 8) {
                Text(plan.targetAppName ?? "Current app")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(plan.risk.rawValue.capitalized)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.orange)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(.thinMaterial)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                Spacer()
            }

            VStack(alignment: .leading, spacing: 6) {
                ForEach(plan.steps) { step in
                    HStack(alignment: .firstTextBaseline) {
                        Text(step.label)
                            .font(.caption.weight(.semibold))
                            .frame(width: 120, alignment: .leading)
                            .lineLimit(1)
                        Text(step.redactedValue)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                }
            }

            HStack {
                Text("Requires confirmation")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Apply", action: apply)
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(14)
        .background(.thinMaterial)
    }
}

private struct FormPlanPreview: View {
    let plan: FormFillPlan

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(plan.appName, systemImage: "list.bullet.rectangle")
                .font(.subheadline.weight(.semibold))

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 7) {
                    ForEach(plan.items) { item in
                        HStack(alignment: .firstTextBaseline) {
                            Text(item.label)
                                .font(.caption.weight(.semibold))
                                .frame(width: 120, alignment: .leading)
                                .lineLimit(1)
                            Text(item.value)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                        }
                    }
                }
            }
            .frame(maxHeight: 110)
        }
        .padding(14)
        .background(.thinMaterial)
    }
}
