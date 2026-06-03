# Manual QA Checklist

Use this checklist before calling a build release-ready. CI cannot fully verify macOS TCC permissions, ScreenCaptureKit, Accessibility control, or menu-bar behavior.

## Build Identity

- Run `./scripts/verify.sh`.
- Run `./scripts/smoke_test_app.sh`.
- Run `./scripts/production_readiness_audit.sh`.
- Confirm `.build/production-readiness.json` lists every release gate and fails on missing production-only external configuration.
- Run `./scripts/notarization_preflight.sh`.
- Confirm it passes only on machines with Developer ID signing and notarization credentials. On this local Apple Development setup, confirm it fails by reporting the missing Developer ID Application signature.
- On a Developer ID machine, run `./scripts/notarize_release.sh`.
- Confirm it submits, staples, runs Gatekeeper assessment, and rebuilds `.build/dist/Nwaboi.zip` with the stapled app.
- Confirm `.build/Nwaboi.app` is signed with an Apple Development identity, not ad-hoc, when a local identity exists.
- Install to a stable path with `./scripts/install_app.sh`.
- Launch with `open -n ~/Applications/Nwaboi.app`.
- Launch with `./scripts/run.sh` and confirm it uses the same installed app path.
- Quit and reopen with `./scripts/quit_app.sh && open -n ~/Applications/Nwaboi.app`.
- Confirm Accessibility permission still works after reopening without rebuilding.
- Do not rebuild while validating an existing permission grant. `./scripts/run.sh --rebuild` rebuilds and reinstalls the stable app, and macOS may require permissions to be granted again for the new signed binary.

## Standby Panel

- Launch Nwaboi.
- Click the menu-bar sparkle icon and confirm the panel opens.
- Click it again and confirm the panel hides.
- Hover the menu-bar icon and confirm the tooltip shows standby state, AI mode, capture count, and last read metadata.
- Press `Control+Option+Space` and confirm the panel toggles.
- Press `Control+Option+Space` from another app and confirm the panel toggles.

## Permission Recovery

- Remove Accessibility permission with `tccutil reset Accessibility com.nwaboi.desktop`.
- Launch Nwaboi.
- Confirm the panel shows Control as missing.
- Click **Control Settings** and confirm System Settings opens.
- Grant Nwaboi Accessibility permission.
- Reopen Nwaboi if required.
- Click **Refresh** and confirm Control shows granted.
- If System Settings shows Nwaboi enabled but Control still shows missing, click **Repair Stale Grant**.
- Confirm Nwaboi quits, Privacy settings opens, and the stale Accessibility and Screen Recording rows are removed.
- Relaunch with `open -n ~/Applications/Nwaboi.app`, grant permissions again, and confirm Control shows granted.

- Remove Screen Recording permission if needed through System Settings.
- Launch Nwaboi.
- Confirm the panel shows Screen as missing.
- Click **Screen Settings** and confirm System Settings opens.
- Grant Screen Recording permission.
- Reopen Nwaboi if required.
- Click **Refresh** and confirm Screen shows granted.

## Screen Capture Visibility

- Start Nwaboi with both permissions granted.
- Confirm status shows **Not watching** before any read.
- Click the eye/read button.
- Confirm status briefly changes to **Reading now**.
- Confirm the menu-bar icon changes to an eye while the read is in progress, even if the panel is hidden.
- Confirm status returns to **Idle** after the read.
- Confirm the menu-bar icon returns to sparkles after the read.
- Confirm the capture count increments.
- Confirm the last capture time and resolution are shown.
- Quit and reopen with `./scripts/quit_app.sh && open -n ~/Applications/Nwaboi.app`.
- Confirm the last capture time, resolution, and capture count are restored.

## AI Mode

- Start without an OpenAI API key.
- Confirm status shows `AI: local fallback`.
- Ask `what is on this screen`.
- Confirm response labels local fallback behavior.

- Open settings and save a valid OpenAI API key.
- Confirm status shows the configured model.
- Click **Test AI**.
- Confirm Settings shows `AI connection: verified <model>`.
- Confirm the audit log records an `AI Test` entry.
- Ask `what is on this screen`.
- Confirm the audit log records an AI request provider matching the model.
- Temporarily use an invalid OpenAI API key.
- Click **Test AI** and confirm failure is shown without sending screen contents.
- Ask `what is on this screen` and confirm Nwaboi reports OpenAI failure then falls back to the local summary.

## Control Safety

- Focus a simple text field in another app.
- Ask `fill focused field with Hello`.
- Confirm Nwaboi creates an action plan and does not change the field immediately.
- Click Cancel.
- Confirm the field is unchanged and activity logs cancellation.

- Ask `fill focused field with Hello` again.
- Click Apply.
- Confirm the text field changes only after Apply.
- Confirm the activity log records the text fill.

## Form Fill Safety

- Save profile fields in settings.
- Open a form with accessible text fields.
- Revoke the Form Filler extension if it is approved.
- Ask `preview form fill`.
- Confirm Nwaboi blocks the preview and asks you to approve Form Filler in Settings.
- Approve the Form Filler extension in Settings.
- Ask `preview form fill`.
- Confirm Nwaboi shows a form fill action plan.
- Confirm no fields are changed before Apply.
- Revoke the Form Filler extension before Apply.
- Confirm the pending form fill plan is cleared or Apply is blocked.
- Approve Form Filler again and prepare a new preview.
- Click Apply.
- Confirm only previewed fields are changed.
- Confirm no submit/send/payment/delete action is triggered.

## Audit Log

- Open `~/Library/Application Support/Nwaboi/audit-log.jsonl`.
- Confirm screen captures, AI requests, permission prompts, action plan creation/cancellation, and fills are logged.
- Confirm screenshots, prompt text, response text, and raw filled values are not stored.
- Open Settings.
- Click **Clear Audit Log**.
- Confirm recent activity clears and the audit file is removed or empty.

## Diagnostics Log

- Open `~/Library/Application Support/Nwaboi/diagnostics-log.jsonl`.
- Confirm startup, permission refresh, capture, AI, settings, and action events are recorded.
- Confirm prompt text, response text, screenshots, raw filled values, API keys, emails, and phone numbers are not stored.
- Open `~/Library/Application Support/Nwaboi/session-health.json`.
- Confirm launch time, heartbeat time, and session state are stored without prompts, screenshots, or screen contents.
- Quit Nwaboi normally and reopen.
- Confirm Settings shows the previous launch closed cleanly.
- Force quit Nwaboi with `pkill -x Nwaboi`, then reopen.
- Confirm Settings shows the previous launch may have crashed or been force quit.
- Open Settings.
- Click **Clear Diagnostics Log**.
- Confirm the diagnostics file is removed or empty.

## Support Bundle

- Open Settings.
- Click **Export Support Bundle**.
- Confirm Finder reveals a `Nwaboi Support <timestamp>` folder on the Desktop.
- Confirm `manifest.json` exists and lists included and skipped files.
- Confirm `diagnostics-log.jsonl`, `session-health.json`, `state.json`, `plugin-approvals.json`, `trusted-plugin-publishers.json`, and `audit-log.jsonl` are included when present.
- Confirm recent `Nwaboi*.crash`, `Nwaboi*.ips`, or `Nwaboi*.diag` files from `~/Library/Logs/DiagnosticReports` are copied under `crash-reports`.
- Confirm `profile.json`, API keys, Keychain items, screenshots, prompts, responses, and raw filled values are not included.
- Search the support bundle for the home directory path, test emails, `Bearer ` tokens, and `sk-` keys. Confirm they are redacted.
- Run `./scripts/export_support_bundle.sh` and confirm it creates the same style of redacted support folder.
- Run `./scripts/test_support_intake.sh`.
- Confirm the local support intake accepts and stores a zipped support bundle plus metadata.
- Leave the support upload endpoint empty and click **Upload Support Bundle**.
- Confirm Nwaboi refuses to upload and asks for an endpoint.
- Configure a local test endpoint or HTTPS support endpoint in Settings and save.
- Click **Upload Support Bundle**.
- Confirm the request is `POST`, content type is `application/zip`, and the payload is the zipped redacted support bundle.
- Confirm no profile file, API key, screenshot, prompt, response, or Keychain item is uploaded.

## Local Data Reset

- Save profile fields in Settings.
- Approve the Form Filler extension.
- Run at least one screen read.
- Confirm `profile.json`, `plugin-approvals.json`, `state.json`, `audit-log.jsonl`, `diagnostics-log.jsonl`, and `session-health.json` exist under `~/Library/Application Support/Nwaboi` where applicable.
- Open Settings.
- Click **Clear Local App Data**.
- Confirm profile fields clear in the UI.
- Confirm support upload endpoint clears in the UI.
- Confirm capture count resets and last read metadata clears.
- Confirm extension active count returns to `0/1 active`.
- Confirm the app reports the API key and macOS permissions were not changed.

## Plugin Manifest Loading

- Confirm the panel shows active extension count as `0/1 active` before approving the bundled plugin.
- Open Settings and confirm the Extensions section lists Form Filler.
- Confirm the Extensions section shows API `0.1` and trust status `Bundled local`.
- Confirm the Extensions section shows a manifest fingerprint.
- Confirm the Extensions section shows `Read current app`, `Read accessibility tree`, and `Set text fields`.
- Confirm `Set text fields` is marked sensitive and the plugin shows confirmation-gated tools.
- Click **Approve**.
- Confirm the panel active extension count updates to `1/1 active`.
- Open `~/Library/Application Support/Nwaboi/plugin-approvals.json`.
- Confirm approval stores plugin id, version, manifest fingerprint, approval time, and permissions only.
- Click **Revoke**.
- Confirm the panel active extension count returns to `0/1 active`.
- Confirm the Extensions section states external plugin code is not executed in this build.
- Temporarily duplicate a tool name in `Plugins/form-filler/plugin.json`.
- Rebuild and launch.
- Confirm the invalid manifest is not loaded.
- Confirm Settings > Extensions shows the rejected manifest path and duplicate tool validation reason.
- Confirm diagnostics log records a `plugin` / `manifest.rejected` warning.
- Revert the manifest and rebuild.
- Launch with `NWABOI_REQUIRE_SIGNED_PLUGINS=true ./scripts/run.sh`.
- Open Settings and confirm Form Filler is shown as blocked/rejected unsigned and cannot be approved.
- Add a trusted publisher key to `~/Library/Application Support/Nwaboi/trusted-plugin-publishers.json` and a matching Ed25519 signature block to a test plugin manifest.
- Relaunch with `NWABOI_REQUIRE_SIGNED_PLUGINS=true ./scripts/run.sh` and confirm the signed test plugin shows `Signature verified`.
- Relaunch without `NWABOI_REQUIRE_SIGNED_PLUGINS` for normal local development.
- Run `./scripts/test_plugin_runner.sh`.
- Confirm it returns a JSON `denied` decision because external plugin execution is disabled by default.
- Run `NWABOI_ENABLE_PLUGIN_EXECUTION=true ./scripts/test_plugin_runner.sh`.
- Confirm it returns a JSON `allowed` decision only for the approved, declared, confirmation-granted tool request.
- Run `./scripts/test_plugin_runner_sandboxed.sh`.
- Confirm it returns the same default JSON `denied` decision while running under `AppBundle/plugin-runner.sb`.
- Run `./scripts/test_plugin_runner_sandbox_policy.sh`.
- Confirm it reports that filesystem writes and network access are denied.
