# Nwaboi Production Plan

This app is not production-ready yet. This document defines the standard required before calling it production-grade.

## Current Truth

- The app is **not continuously watching the screen**.
- It captures the screen only when the user clicks the read button or submits a prompt that needs screen context.
- The UI must show `Reading now` during capture and return to `Idle` or `Not watching` afterward.
- The current control path can set text fields, but it must not submit forms, send messages, make payments, delete data, or click final actions without explicit confirmation.
- Model-backed AI works only when an OpenAI API key is configured. Otherwise, Nwaboi uses a local accessibility-tree fallback summary.

## Production Requirements

### Privacy and Consent

- Always-visible capture status.
- Menu-bar capture state indicator and tooltip for hidden-panel visibility.
- Persisted capture count.
- Persisted last capture timestamp and resolution.
- No persisted screenshots, prompts, responses, or screen contents.
- No hidden continuous screen recording.
- Explicit confirmation before sensitive actions.
- Structured confirmation before all current mutating UI actions. Completed for text fill and form fill.
- Extension approval gate before form-fill control. Completed for bundled Form Filler.
- Sensitive-field detection for passwords, OTP, payment cards, bank details, and government IDs. Implemented as tested form-fill policy.
- Local audit log with user-visible action history. Completed for capture/action metadata.
- In-app settings for API key, model, and profile fields. Completed.
- Clear data retention policy. Completed for audit metadata: 30 days or 1,000 entries, with user clear action.
- Full local app data reset for profile, capture metadata, logs, session health, and extension approvals. Completed.

### AI Runtime

- Provider abstraction for OpenAI and future local/provider models.
- Real screenshot + accessibility context sent to the model only on user request.
- Provider status visible in the UI.
- Live text-only OpenAI connection test in Settings. Completed.
- Explicit OpenAI request timeouts for connection tests and screen reasoning. Completed.
- Request failure fallback that does not pretend to be model output.
- Persisted local audit log for captures and control attempts.
- Tool/action planner that returns structured action plans, not free-form text execution. Started for text fill and form fill.
- Evals for form detection, field matching, and refusal/confirmation behavior.

### macOS Platform

- Stable code signing.
- Hardened Runtime. Implemented for release builds.
- Notarization before public distribution. Workflow and preflight implemented; completion requires Developer ID and notary credentials.
- Permission reset/recovery UX. In-panel settings links, refresh, stable installed launch path, and stale-grant repair flow implemented.
- Dedicated Settings window.
- Global hotkey. Implemented as `Control+Option+Space`.
- Menu-bar lifecycle tests.
- Crash reporting and structured logs. Privacy-safe local diagnostics log, local interrupted-session detection, redacted support-bundle export with Nwaboi crash report collection, opt-in support-bundle upload client, and minimal support intake service implemented; hosted HTTPS deployment pending.

### Plugin System

- Manifest validation. Completed for local JSON manifests.
- Rejected manifest visibility and diagnostics. Completed in Settings.
- Permission review, explicit local approval, manifest fingerprint binding, and approval-gated bundled Form Filler control. Completed in Settings.
- Versioned plugin API. Started with manifest `apiVersion` validation for API `0.1`.
- Plugin signing or trust model. Started with visible trust status, trusted publisher public-key store, Ed25519 manifest signature verification, and strict unsigned/unverified plugin rejection via `NWABOI_REQUIRE_SIGNED_PLUGINS=true`.
- Sandboxed execution. Started with bundled out-of-process `NwaboiPluginRunner` JSON protocol, fail-closed execution policy, and macOS `sandbox-exec` profile that denies runner network access and filesystem writes. A stricter deny-default runner sandbox is still pending.
- No unrestricted filesystem/network access by default.

### Testing

- Unit tests for form matching, sensitive-field filtering, plugin manifest validation, audit retention, provider parsing, and action-plan safety.
- Integration tests for accessibility snapshots where feasible.
- Manual QA checklist for permissions, signing, quitting/reopening, and screen capture. Completed as `docs/MANUAL_QA.md`.
- Regression tests for scripts/build packaging. Local installed-app smoke test added for release install, Hardened Runtime, launch, session health, and clean quit.
- Production readiness audit. Added JSON release gate report covering verification, smoke, release package, support intake, Hardened Runtime, Developer ID signing, notarization credentials, and support endpoint configuration.

## Near-Term Milestones

1. Add real AI provider configuration and status. Completed.
2. Add visible capture status and persisted capture metadata. Completed.
3. Add persisted audit log. Completed.
4. Add settings UI for API key and profile data. Completed.
5. Add structured action planner with confirmation. Started for text fill and form fill.
6. Add tests and CI. Tests started for core audit, action-plan, and plugin-manifest behavior; GitHub Actions CI added.
7. Move to an Xcode project with Hardened Runtime and notarization flow. Hardened runtime, release packaging, and notarization preflight added for the current SPM bundle path; Xcode project still pending.
