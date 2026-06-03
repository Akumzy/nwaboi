# Notarization

This project can build a signed release zip, but notarization requires Apple Developer credentials and a Developer ID Application certificate.

For the full external release handoff, including support endpoint setup, see [EXTERNAL_RELEASE_SETUP.md](EXTERNAL_RELEASE_SETUP.md).

## Prerequisites

- Apple Developer Program membership.
- A valid `Developer ID Application` certificate installed in the login keychain.
- An App Store Connect API key or Apple ID notarytool credentials.

Check available signing identities:

```sh
security find-identity -v -p codesigning
```

## Build Release Package

```sh
chmod +x scripts/package_release.sh
./scripts/package_release.sh
```

This creates:

```txt
.build/dist/Nwaboi.zip
```

Release builds are signed with hardened runtime when `scripts/build_app.sh release` is used. If no Developer ID Application identity is installed, the script falls back to Apple Development signing, which is suitable for local testing but not public distribution.

## Preflight

Run the release notarization preflight before calling a build distributable:

```sh
chmod +x scripts/notarization_preflight.sh
./scripts/notarization_preflight.sh
```

The preflight builds `.build/dist/Nwaboi.zip`, verifies Hardened Runtime, requires a `Developer ID Application` signature, and checks notarization credentials. It is expected to fail on machines that only have an Apple Development certificate.

Credential options:

```sh
NWABOI_NOTARY_PROFILE=nwaboi-notary ./scripts/notarization_preflight.sh
```

or:

```sh
NWABOI_NOTARY_KEY=/path/to/AuthKey_KEYID.p8 \
NWABOI_NOTARY_KEY_ID=KEYID \
NWABOI_NOTARY_ISSUER=ISSUER_ID \
./scripts/notarization_preflight.sh
```

## Submit For Notarization

Use the automated release script after preflight prerequisites are configured:

```sh
chmod +x scripts/notarize_release.sh
NWABOI_NOTARY_PROFILE=nwaboi-notary ./scripts/notarize_release.sh
```

or:

```sh
NWABOI_NOTARY_KEY=/path/to/AuthKey_KEYID.p8 \
NWABOI_NOTARY_KEY_ID=KEYID \
NWABOI_NOTARY_ISSUER=ISSUER_ID \
./scripts/notarize_release.sh
```

The script runs preflight, submits `.build/dist/Nwaboi.zip`, waits for notarization, staples `.build/Nwaboi.app`, runs Gatekeeper assessment, and rebuilds the zip with the stapled app.

Manual commands are below for debugging.

Using an App Store Connect API key:

```sh
xcrun notarytool submit .build/dist/Nwaboi.zip \
  --key /path/to/AuthKey_KEYID.p8 \
  --key-id KEYID \
  --issuer ISSUER_ID \
  --wait
```

Using a stored notarytool profile:

```sh
xcrun notarytool store-credentials nwaboi-notary
xcrun notarytool submit .build/dist/Nwaboi.zip --keychain-profile nwaboi-notary --wait
```

## Staple

After successful notarization:

```sh
xcrun stapler staple .build/Nwaboi.app
spctl --assess --type execute --verbose .build/Nwaboi.app
```

## Current Status

- Local app bundle signing: implemented.
- Entitlements file: implemented.
- Hardened runtime for release builds: implemented.
- Release zip packaging: implemented.
- Notarization preflight: implemented.
- Notary submission/stapling script: implemented; requires Apple Developer credentials.
