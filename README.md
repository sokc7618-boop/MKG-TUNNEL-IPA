# MKG TUNNEL IPA

iOS SwiftUI source and GitHub Actions CI for **MKG TUNNEL**.

The app uses SwiftUI with XcodeGen (`project.yml`). GitHub Actions builds the
IPA on a macOS runner and uploads it as an artifact (and attaches it to a
GitHub Release when a `v*` tag is pushed).

## Folder layout

```text
MKG TUNNEL IPA/
  .github/workflows/deployment.yaml   GitHub Actions CI
  deployment.yaml                     Mirror of the workflow YAML
  MKGTunnel/                          SwiftUI app source + Assets.xcassets
  project.yml                         XcodeGen project definition
  ExportOptions.plist                 Local export template
  build-ipa.sh                        Local macOS build helper
```

## CI: GitHub Actions

Push this folder as a GitHub repository, then the workflow runs on:

- Push to `main` / `master`
- Push of a tag like `v1.0.0`
- Manual run from **Actions → Build MKG TUNNEL IPA → Run workflow**

The workflow:

1. Installs XcodeGen and generates `MKGTunnel.xcodeproj`.
2. Archives the `MKG TUNNEL` app for `generic/platform=iOS`.
3. Exports a signed IPA if Apple signing secrets are configured; otherwise
   builds an unsigned IPA fallback.
4. Uploads `MKG TUNNEL-<version>-<build>.ipa` as a workflow artifact.
5. On `v*` tags, creates a GitHub Release with the IPA attached.

### Optional Apple signing secrets

Add these repository **Settings → Secrets and variables → Actions** if you want
a signed IPA:

| Secret | Value |
| :--- | :--- |
| `BUILD_CERTIFICATE_BASE64` | Base64 of your `.p12` signing certificate |
| `P12_PASSWORD` | Password for the `.p12` |
| `PROVISIONING_PROFILE_BASE64` | Base64 of the `.mobileprovision` |
| `APPLE_TEAM_ID` | 10-character Apple Developer Team ID |

Without those secrets the workflow still succeeds and produces an unsigned
IPA, which must be signed with your certificate/profile before installing on a
device.

### Run from Git

```bash
cd "MKG TUNNEL IPA"
git init
git branch -M main
git add .
git commit -m "MKG TUNNEL iOS app + IPA build CI"
git remote add origin https://github.com/<your-account>/<your-repo>.git
git push -u origin main
```

## Local build on macOS

```bash
cd "MKG TUNNEL IPA"
brew install xcodegen
xcodegen generate
open MKGTunnel.xcodeproj
```

Set your Apple Developer Team under **Signing & Capabilities**, then Archive →
Distribute App. Or run `./build-ipa.sh` after setting your team ID.

## Current scope

This is the branded SwiftUI app shell and navigation for **MKG TUNNEL**
(Home, Servers, Settings, connection timer, data usage UI). The native
Network Extension / Xray tunnel engine is not included yet.
