#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="MKG TUNNEL"
SCHEME="MKGTunnel"
PROJECT="MKGTunnel.xcodeproj"
VERSION="${VERSION:-1.0.0}"
BUILD_NUMBER="${BUILD_NUMBER:-$(date +%Y%m%d%H%M)}"

command -v xcodegen >/dev/null 2>&1 || {
  echo "xcodegen is required. Install it with: brew install xcodegen"
  exit 1
}

xcodegen generate --spec project.yml
rm -rf build
mkdir -p build/ipa

if [ -n "${APPLE_TEAM_ID:-}" ]; then
  cat > build/ExportOptions.plist <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>method</key>
    <string>${EXPORT_METHOD:-development}</string>
    <key>signingStyle</key>
    <string>automatic</string>
    <key>teamID</key>
    <string>${APPLE_TEAM_ID}</string>
    <key>stripSwiftSymbols</key>
    <true/>
    <key>compileBitcode</key>
    <false/>
</dict>
</plist>
PLIST
  xcodebuild archive \
    -project "$PROJECT" \
    -scheme "$SCHEME" \
    -configuration Release \
    -destination 'generic/platform=iOS' \
    -archivePath "build/${APP_NAME}.xcarchive" \
    -allowProvisioningUpdates \
    DEVELOPMENT_TEAM="$APPLE_TEAM_ID" \
    MARKETING_VERSION="$VERSION" \
    CURRENT_PROJECT_VERSION="$BUILD_NUMBER" \
    CODE_SIGN_STYLE=Automatic
  xcodebuild -exportArchive \
    -archivePath "build/${APP_NAME}.xcarchive" \
    -exportOptionsPlist build/ExportOptions.plist \
    -exportPath build/ipa \
    -allowProvisioningUpdates
  IPA_FILE="$(find build/ipa -maxdepth 1 -name '*.ipa' -print -quit)"
  [ -n "$IPA_FILE" ] || { echo "No signed IPA produced"; exit 1; }
  cp "$IPA_FILE" "build/${APP_NAME}-${VERSION}-${BUILD_NUMBER}.ipa"
  echo "Signed IPA: build/${APP_NAME}-${VERSION}-${BUILD_NUMBER}.ipa"
else
  xcodebuild archive \
    -project "$PROJECT" \
    -scheme "$SCHEME" \
    -configuration Release \
    -destination 'generic/platform=iOS' \
    -archivePath "build/${APP_NAME}.xcarchive" \
    CODE_SIGNING_ALLOWED=NO \
    CODE_SIGNING_REQUIRED=NO \
    CODE_SIGN_IDENTITY="" \
    DEVELOPMENT_TEAM="" \
    MARKETING_VERSION="$VERSION" \
    CURRENT_PROJECT_VERSION="$BUILD_NUMBER"
  APP_PATH="$(find "build/${APP_NAME}.xcarchive/Products/Applications" -maxdepth 1 -name '*.app' -print -quit)"
  [ -n "$APP_PATH" ] || { echo "No .app found in archive"; exit 1; }
  mkdir -p build/ipa/Payload
  cp -R "$APP_PATH" build/ipa/Payload/
  (cd build/ipa && zip -qry "../${APP_NAME}-${VERSION}-${BUILD_NUMBER}.ipa" Payload)
  echo "Unsigned IPA: build/${APP_NAME}-${VERSION}-${BUILD_NUMBER}.ipa"
fi
