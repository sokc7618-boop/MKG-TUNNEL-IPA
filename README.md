# MKG TUNNEL IPA (GitHub Actions CI)

Folder នេះត្រូវបានរៀបចំរួចរាល់សម្រាប់ **build `.ipa` របស់ App `MKG TUNNEL` ដោយស្វ័យប្រវត្តិ** តាមរយៈ GitHub Actions (`macos-latest`) ដោយមិនចាំបាច់មាន Mac ផ្ទាល់ខ្លួន។

## រចនាសម្ព័ន្ធ Folder

```text
MKG TUNNEL IPA/
├── .github/
│   └── workflows/
│       └── deployment.yaml   # GitHub Actions CI សម្រាប់ build IPA
├── .gitignore
├── project.yml               # XcodeGen configuration (MKG TUNNEL)
├── ExportOptions.plist       # Export settings សម្រាប់ Signed IPA
├── build-ipa.sh              # Script សម្រាប់ build លើ macOS ផ្ទាល់
└── MKGTunnel/                # SwiftUI source code & assets
```

## របៀប Upload ទៅ GitHub និង Build IPA

```bash
cd "MKG TUNNEL IPA"
git init
git add .
git commit -m "Initial commit: MKG TUNNEL iOS + CI"
git branch -M main
git remote add origin https://github.com/<USERNAME>/<REPO_NAME>.git
git push -u origin main
```

1. ចូលទៅ Repository លើ GitHub → ផ្ទាំង **Actions**
2. ជ្រើស **Build MKG TUNNEL IPA** → អ្នកអាចរង់ចាំ build ស្វ័យប្រវត្តិ ឬចុច **Run workflow**
3. ពេល build ជោគជ័យ ចុចទាញយក `.ipa` នៅផ្នែក **Artifacts** (`MKG-TUNNEL-unsigned-ipa`)

## Build Modes

| Mode | តម្រូវការ | ប្រើសម្រាប់ |
| :--- | :--- | :--- |
| **unsigned** (default) | មិនត្រូវការ Apple Developer Account | Sideload តាម AltStore, Sideloadly, TrollStore, ឬ sign ក្រោយ |
| **signed** | ត្រូវការ GitHub Secrets ខាងក្រោម | Install ផ្ទាល់ / Ad Hoc / TestFlight / App Store |

### GitHub Secrets សម្រាប់ Signed IPA (ស្រេចចិត្ត)

ចូល **Settings → Secrets and variables → Actions → New repository secret**:

- `BUILD_CERTIFICATE_BASE64` — ឯកសារ `.p12` ដែល encode ជា base64
- `P12_PASSWORD` — ពាក្យសម្ងាត់ `.p12`
- `PROVISIONING_PROFILE_BASE64` — ឯកសារ `.mobileprovision` ដែល encode ជា base64
- `KEYCHAIN_PASSWORD` — ពាក្យសម្ងាត់ keychain បណ្តោះអាសន្ន
- `APPLE_TEAM_ID` — Apple Developer Team ID

### បង្កើត Release ស្វ័យប្រវត្តិ

```bash
git tag v1.0.0
git push origin v1.0.0
```

GitHub Actions នឹង build `.ipa` ហើយភ្ជាប់ file `.ipa` ទៅកាន់ GitHub Release ដោយស្វ័យប្រវត្តិ។

> **Engine ពិត:** App បញ្ចូល **Xray-core** (VLESS gRPC/TLS `serviceName=mekong` + WebSocket/TLS) និង **hev-socks5-tunnel** ក្នុង `MKGTunnelPacketExtension`។ GitHub Actions បង្កើត `XRay.xcframework` ពី `Vendor/vless-core` ជាមុន រួច Archive IPA។ គ្មានលេខល្បឿន Random ឬ Fake Connected ទេ — ស្ថានភាព និងទិន្នន័យប្រើប្រាស់មកពី Tunnel ពិត។
