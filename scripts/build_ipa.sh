#!/usr/bin/env bash
set -euo pipefail

if ! command -v xcodegen >/dev/null 2>&1; then
  echo "Installing xcodegen via Homebrew..."
  brew install xcodegen
fi

xcodegen generate

xcodebuild \
  -project ContablePro.xcodeproj \
  -scheme ContablePro \
  -configuration Release \
  -sdk iphoneos \
  -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  clean build

rm -rf Payload ContablePro.ipa
mkdir -p Payload
cp -R build/Build/Products/Release-iphoneos/ContablePro.app Payload/
zip -qry ContablePro.ipa Payload
echo "Done: $(pwd)/ContablePro.ipa"
