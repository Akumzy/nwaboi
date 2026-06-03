# External Release Setup

Use this when the local engineering gates pass but production readiness still fails on external configuration.

## Required External Inputs

1. Apple Developer Program membership.
2. `Developer ID Application` certificate installed in the login keychain.
3. Notarization credentials:
   - either a stored notarytool profile in `NWABOI_NOTARY_PROFILE`
   - or App Store Connect API key values in `NWABOI_NOTARY_KEY`, `NWABOI_NOTARY_KEY_ID`, and `NWABOI_NOTARY_ISSUER`
4. HTTPS deployment of the support intake endpoint.

## Support Intake Deployment

The included intake service accepts redacted support bundle zips:

```sh
python3 support/intake_server.py \
  --host 127.0.0.1 \
  --port 8765 \
  --storage-dir /var/lib/nwaboi/support-intake
```

Deploy it behind HTTPS and route:

```txt
POST /nwaboi/support
```

Expected request:

- `Content-Type: application/zip`
- `X-Nwaboi-Support-Archive: <archive name>`
- raw zipped support bundle body

After deployment, set:

```sh
export NWABOI_SUPPORT_UPLOAD_ENDPOINT=https://your-support-host.example/nwaboi/support
```

## Notarization Setup

Stored keychain profile:

```sh
xcrun notarytool store-credentials nwaboi-notary
export NWABOI_NOTARY_PROFILE=nwaboi-notary
```

App Store Connect API key:

```sh
export NWABOI_NOTARY_KEY=/path/to/AuthKey_KEYID.p8
export NWABOI_NOTARY_KEY_ID=KEYID
export NWABOI_NOTARY_ISSUER=ISSUER_ID
```

## Final Release Gate

Run:

```sh
./scripts/production_readiness_audit.sh
```

The audit must report:

```json
{
  "overall": "pass"
}
```

Then create the notarized release:

```sh
./scripts/notarize_release.sh
```

Expected final artifact:

```txt
.build/dist/Nwaboi.zip
```

## Current Local Machine Status

The current machine has an Apple Development signing identity only. Public distribution cannot pass until a `Developer ID Application` certificate and notarization credentials are installed.
