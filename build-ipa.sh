#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

command -v xcodegen >/dev/null 2>&1 || {
  echo "xcodegen is required. Install it with: brew install xcodegen"
  exit 1
}

if grep -q '<string></string>' ExportOptions.plist; then
  echo "Set your Apple Developer teamID in ExportOptions.plist before building."
  exit 1
fi

xcodegen generate
rm -rf build
mkdir -p build

xcodebuild \
  -project MKGTunnel.xcodeproj \
  -scheme MKGTunnel \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath build/MKGTunnel.xcarchive \
  archive

xcodebuild \
  -exportArchive \
  -archivePath build/MKGTunnel.xcarchive \
  -exportOptionsPlist ExportOptions.plist \
  -exportPath build/ipa

echo "IPA output: build/ipa/"
