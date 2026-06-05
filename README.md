# Nwaboi

![Nwaboi logo](Brand/nwaboi-logo.svg)

Nwaboi is a macOS-first standby assistant prototype. It runs as a menu-bar app, opens a floating assistant panel, reads the current app/window through macOS Accessibility APIs, captures the screen through ScreenCaptureKit, can send requested screen context to OpenAI when configured, and can use native computer-control actions to left/right/middle-click, type, scroll, drag, and observe the screen again.

## Current MVP

- Menu-bar standby app with floating panel.
- Screen Recording and Accessibility permission checks.
- Current app/window accessibility snapshot.
- Visible screen capture status: not watching, reading now, idle, or failed.
- ScreenCaptureKit display screenshots on user request.
- Persisted capture metadata so last capture evidence survives app restart.
- OpenAI Responses API integration when configured.
- Local fallback summary when OpenAI is not configured.
- Persisted audit log for screen reads, AI requests, permission prompts, form previews/applies, text fills, and errors.
- Structured action plans with explicit confirmation before mutating UI.
- Basic form-fill preview using locally saved profile fields.
- Focused-field text fill command.
- Plugin manifest foundation for future extension points.
- Extension approval in Settings showing loaded plugin permissions and confirmation gates.
- Local session health tracking for clean exits and interrupted previous launches.

## Run

For permission testing, install the signed app to a stable path first:

```sh
chmod +x scripts/build_app.sh scripts/run.sh scripts/install_app.sh
./scripts/install_app.sh
open -n ~/Applications/Nwaboi.app
```

Grant macOS permissions to this installed app.

For quick development runs:

```sh
chmod +x scripts/build_app.sh scripts/run.sh scripts/install_app.sh
./scripts/run.sh
```

To rebuild, reinstall to the stable path, and launch:

```sh
./scripts/run.sh --rebuild
```

The build output bundle is created at:

```txt
.build/Nwaboi.app
```

`scripts/run.sh` launches `~/Applications/Nwaboi.app` by default so macOS permissions stay tied to one app bundle path.

Use `Control+Option+Space` to toggle the standby panel from anywhere.

## Permissions

macOS requires two separate permissions:

- **Screen Recording** for screenshots/screen context.
- **Accessibility** for reading and controlling UI elements.

After granting permissions in System Settings, restart Nwaboi.

The panel shows a recovery section when either permission is missing. Use **Screen Settings** or **Control Settings** to open the relevant macOS privacy pane, then use **Refresh** after changing the toggle.

For normal launches after permissions are granted, use the stable installed app:

```sh
open -n ~/Applications/Nwaboi.app
```

For development launches after permissions are granted, use:

```sh
./scripts/run.sh
```

Use `./scripts/run.sh --rebuild` only when you have changed the source code. It rebuilds, reinstalls to `~/Applications/Nwaboi.app`, and launches that installed app.

The build script signs the app with the first available Apple Development signing identity. If no signing identity exists, it falls back to ad-hoc signing, which can make macOS Accessibility grants stale after rebuilds.

If System Settings shows Nwaboi enabled but the app still reports missing control permission:

```sh
./scripts/quit_app.sh
open -n ~/Applications/Nwaboi.app
```

If it still fails after a rebuild, use the panel's **Repair Stale Grant** button or reset the stale TCC grants once:

```sh
./scripts/repair_permissions.sh
open -n ~/Applications/Nwaboi.app
```

## How To Know Whether It Is Watching

Nwaboi does not continuously watch the screen in this build. The panel shows:

- **Not watching** before any screen capture has run.
- **Reading now** only while a requested capture is in progress.
- **Idle** after the capture completes.
- **Read failed** when permission or capture fails.

The status strip also shows the last capture time, capture resolution, capture count, and whether the answer came from OpenAI or the local fallback.

The menu-bar icon mirrors the same state even when the panel is hidden:

- Sparkles means standby, not actively reading.
- Eye means a requested read is in progress.
- Warning triangle means the last read failed.

Hover the menu-bar icon to see the current state, AI mode, capture count, and last read metadata.

Capture status metadata is stored locally at:

```txt
~/Library/Application Support/Nwaboi/state.json
```

This file stores capture count, last capture timestamp, and capture resolution only. It does not store screenshots, prompt text, response text, or screen contents.

## Audit Log

Nwaboi writes a local JSONL audit log at:

```txt
~/Library/Application Support/Nwaboi/audit-log.jsonl
```

The log records metadata only, such as timestamp, target app, action kind, provider, and capture size. It does not store screenshots or prompt/response content.

Retention:

- Nwaboi keeps audit entries for up to 30 days.
- Nwaboi keeps at most 1,000 audit entries.
- You can clear the audit log from the Settings sheet under Privacy.

## Diagnostics Log

Nwaboi writes a separate privacy-safe diagnostics log at:

```txt
~/Library/Application Support/Nwaboi/diagnostics-log.jsonl
```

Diagnostics record operational metadata such as subsystem, event, level, and bounded metadata for debugging. They redact sensitive metadata keys such as API keys, prompt/response content, screenshots, images, emails, phone numbers, passwords, and raw values.

Nwaboi also writes local session health metadata at:

```txt
~/Library/Application Support/Nwaboi/session-health.json
```

This records launch time, heartbeat time, and whether the last run shut down cleanly. It helps detect crashes or force quits. It does not upload crash reports.

## Support Bundle

Use **Settings → Privacy → Export Support Bundle** to create a local troubleshooting folder on your Desktop. You can also run:

```sh
./scripts/export_support_bundle.sh
```

The support bundle includes:

- redacted diagnostics log
- session health
- capture metadata
- extension approvals
- trusted plugin publisher public keys
- audit log
- up to five recent Nwaboi macOS crash reports
- a manifest describing included and skipped files

It does not include profile fields, API keys, screenshots, prompts, responses, or Keychain items. Home directory paths, emails, bearer tokens, and OpenAI-style API keys are redacted from copied text files.

Remote support upload is opt-in. Add a support upload endpoint in Settings, save, then click **Upload Support Bundle**. Nwaboi exports a fresh redacted support bundle, archives it as a zip, and sends only that zip with `Content-Type: application/zip` to the configured endpoint. No upload happens when the endpoint is empty.

A minimal support intake service is included for deployment or local QA:

```sh
python3 support/intake_server.py --host 127.0.0.1 --port 8765 --storage-dir .build/support-intake
```

It accepts `POST /nwaboi/support` with `application/zip`, stores the archive, and writes request metadata. Verify it with:

```sh
./scripts/test_support_intake.sh
```

For production, deploy the intake service behind HTTPS and set that URL as the support upload endpoint.

Retention:

- Nwaboi keeps diagnostics for up to 14 days.
- Nwaboi keeps at most 2,000 diagnostic entries.
- You can clear the diagnostics log from the Settings sheet under Privacy.

Use **Clear Local App Data** in Settings to remove app-owned local privacy data in one action:

- profile fields
- support upload endpoint
- capture metadata
- audit log
- diagnostics log
- session health
- extension approvals
- trusted plugin publisher public keys

This does not remove the OpenAI API key from Keychain and does not revoke macOS Screen Recording or Accessibility permissions. Clear the API key by emptying the key field and saving Settings. Revoke macOS permissions in System Settings.

## Configure Real AI

Without configuration, Nwaboi uses a local fallback based on the macOS accessibility tree.

To enable model-backed vision reasoning, open the Nwaboi panel, click the gear icon, and save:

- OpenAI API key
- model name
- computer control model name

The API key is stored in macOS Keychain. Model names are stored in user defaults. The standard model is used for screen Q&A and fallback planning; the computer control model defaults to `gpt-5.5` and is used for native computer-use actions.

Use **Test AI** in Settings to make a live text-only request to OpenAI with the API key and model currently shown in the form. This does not send screenshots, prompts from the panel, accessibility trees, or screen contents. A successful test updates the Settings status to `AI connection: verified <model>` and records an `AI Test` audit entry.

OpenAI requests use explicit timeouts: 20 seconds for **Test AI** and 60 seconds for screen reasoning. If a model request fails or times out, Nwaboi reports the failure and falls back to the local accessibility-tree summary instead of pretending model output succeeded.

You can also use the legacy file config path:

```sh
mkdir -p ~/.nwaboi
cat > ~/.nwaboi/config.json <<'JSON'
{
  "openAIAPIKey": "YOUR_API_KEY",
  "openAIModel": "gpt-4.1-mini",
  "openAIComputerModel": "gpt-5.5"
}
JSON
```

Then quit and reopen Nwaboi:

```sh
./scripts/quit_app.sh
./scripts/run.sh
```

When configured, the status strip will show `AI: gpt-4.1-mini`. Nwaboi sends screen context only when you ask it to read, answer from, or act on the current screen.

## Profile

Open the gear icon to save profile fields used by form filling. Profile fields are stored locally at:

```txt
~/Library/Application Support/Nwaboi/profile.json
```

Nwaboi no longer fills forms with demo data. Saved profile fields are presets, not the only fill source. You can also tell Nwaboi what to fill in the current moment, such as `fill email with akuma@example.com` or `fill name Akuma, phone 555-0100`.

Preset form filling uses saved profile values. If no saved profile field matches a visible form field, it previews zero updates.

Form filling skips sensitive labels such as passwords, OTPs, card fields, bank fields, government IDs, and similar fields.

## Early Commands

Inside the panel:

- `read screen`
- `what is on this screen`
- `fill out the visible form`
- `click the Save button`
- `drag the selected file into the folder`
- `copy the selected text`
- `search for akuma@example.com`
- `type Hello into the focused field`
- `resize the window so I can see the sidebar`
- `scroll down and open the next result`
- `preview form fill`
- `fill this form with my preset`

General action requests use the native computer-control loop when OpenAI is configured: Nwaboi asks the model for the next UI action batch, executes it, captures the screen again, and repeats until the task is done or a follow-up question is needed. A screenshot action is treated as an observation boundary, so Nwaboi captures the screen and asks the model to continue before running any later actions in that batch. High-risk actions such as payments, credential entry, account deletion, data deletion, or final submission require confirmation; when the user confirms, Nwaboi resumes the same native computer-use call with the acknowledged safety checks instead of starting over.

The legacy form-fill preview remains available for saved profile presets and is blocked until the Form Filler extension is approved in Settings.

## Extension Model

Plugins are described by JSON manifests under `Plugins/<plugin-id>/plugin.json`. The runtime currently loads validated manifests only; executing third-party plugin code should be added after sandboxing and permission prompts are in place.

Open Settings, then review **Extensions** to see each discovered plugin, its API version, trust status, declared permissions, whether any permission is sensitive, and whether the plugin declares confirmation-gated tools. Approve a plugin before it is counted as active. Revoke approval when it should no longer be trusted.

The current trust mode is local development. Bundled plugins are shown as **Bundled local** and still require explicit approval. Set `NWABOI_REQUIRE_SIGNED_PLUGINS=true` before launching to exercise strict production trust mode; in that mode unsigned or unverified plugins cannot be approved.

Strict mode verifies Ed25519 signatures against trusted publisher public keys stored at:

```txt
~/Library/Application Support/Nwaboi/trusted-plugin-publishers.json
```

Expected format:

```json
{
  "publishers": [
    {
      "keyID": "publisher-key-id",
      "displayName": "Publisher Name",
      "publicKeyBase64": "base64-ed25519-public-key"
    }
  ]
}
```

Plugin signatures cover the manifest identity, name, version, API version, entrypoint, permissions, and tool declarations. The signature block itself is not part of the signing payload. A full OS sandbox is still required before third-party code execution is production-safe.

Nwaboi also builds a separate `NwaboiPluginRunner` executable. The runner reads a single JSON `PluginExecutionRequest` from stdin, validates manifest safety, approval, declared tool name, and confirmation status, then returns a JSON `PluginExecutionDecision` to stdout. External execution is disabled unless `NWABOI_ENABLE_PLUGIN_EXECUTION=true` is set, so the runner fails closed by default.

`AppBundle/plugin-runner.sb` is a macOS sandbox profile for the runner. It denies network access and filesystem writes while allowing enough launch-time access for the Swift runtime. This is an enforceable sandbox boundary, but it is not yet a final deny-default plugin sandbox.

Test the runner contract with:

```sh
./scripts/test_plugin_runner.sh
./scripts/test_plugin_runner_sandboxed.sh
./scripts/test_plugin_runner_sandbox_policy.sh
```

Invalid plugin manifests are shown in the same Extensions section under **Rejected manifests** with the manifest path and validation reason. Invalid manifests are not loaded, cannot be approved, and are logged to diagnostics.

Plugin approvals are stored locally at:

```txt
~/Library/Application Support/Nwaboi/plugin-approvals.json
```

An approval matches only the exact plugin id, version, permission set, entrypoint, tools, and manifest fingerprint. If a plugin changes version, permissions, entrypoint, declared tools, descriptions, or input schema, Nwaboi treats it as unapproved again. The bundled Form Filler extension must be approved before Nwaboi can preview or apply form fills. External plugin code is still not executed in this build.

Manifest validation currently enforces:

- non-empty id, name, version, API version, and entrypoint
- supported API version, currently `0.1`
- lowercase kebab-case plugin id
- at least one tool
- unique tool names
- non-empty tool names and descriptions
- non-empty signature fields when a signature block is declared
- sensitive permissions require at least one confirmation-gated tool

Sensitive permissions are `set_text_fields`, `click`, `network`, and `secrets`.

## Verify

Run the local verification gate with:

```sh
chmod +x scripts/verify.sh
./scripts/verify.sh
```

This runs tests, builds the app bundle, and verifies the code signature.

Run the installed-app smoke test with:

```sh
chmod +x scripts/smoke_test_app.sh
./scripts/smoke_test_app.sh
```

This installs the release app to `~/Applications/Nwaboi.app`, verifies the bundle, confirms Hardened Runtime, launches the installed app, checks session health, and confirms clean quit.

CI runs the same core checks on GitHub Actions using [`.github/workflows/ci.yml`](.github/workflows/ci.yml). macOS permission behavior still requires the manual checklist in [docs/MANUAL_QA.md](docs/MANUAL_QA.md).

## Release Packaging

Create a release zip with:

```sh
chmod +x scripts/package_release.sh
./scripts/package_release.sh
```

Run the notarization preflight before distribution:

```sh
chmod +x scripts/notarization_preflight.sh
./scripts/notarization_preflight.sh
```

This preflight requires a Developer ID Application signature and configured notarization credentials. It is expected to fail on a local-only Apple Development signed build.

After preflight is passing, notarize, staple, assess, and rebuild the release zip with:

```sh
NWABOI_NOTARY_PROFILE=nwaboi-notary ./scripts/notarize_release.sh
```

Run the production readiness audit to get a JSON report across local verification, smoke, release packaging, support intake, signing, notarization credentials, and support upload configuration:

```sh
chmod +x scripts/production_readiness_audit.sh
NWABOI_SUPPORT_UPLOAD_ENDPOINT=https://support.example.com/nwaboi \
./scripts/production_readiness_audit.sh
```

The report is written to:

```txt
.build/production-readiness.json
```

The audit must pass before calling a build production-ready. On this local machine it is expected to fail until Developer ID signing, notarization credentials, and a real support upload endpoint are configured.

Notarization requires Apple Developer credentials and a Developer ID Application certificate. See [docs/NOTARIZATION.md](docs/NOTARIZATION.md).

For the exact external setup needed after local gates pass, see [docs/EXTERNAL_RELEASE_SETUP.md](docs/EXTERNAL_RELEASE_SETUP.md).

## Production Status

This is still a prototype, not a production-ready app. The current production plan and remaining gates are in [docs/PRODUCTION_PLAN.md](docs/PRODUCTION_PLAN.md).
