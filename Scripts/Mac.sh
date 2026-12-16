#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
xcodebuild -project SignProMax.xcodeproj -scheme SignProMax -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath build/mac CODE_SIGN_IDENTITY=- build
stage="$(mktemp -d "$PWD/build/mac-stage.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
app="$stage/Sign Pro Max.app"
ditto --noextattr --norsrc "build/mac/Build/Products/Release/Sign Pro Max.app" "$app"
codesign --remove-signature "$app"
xcrun strip -S -x "$app/Contents/MacOS/Sign Pro Max"
codesign --force --sign - --entitlements Mac.entitlements "$app"
codesign --verify --deep --strict "$app"
ditto -c -k --keepParent "$app" build/SignProMax-macOS.zip
unzip -tq build/SignProMax-macOS.zip
ditto -x -k build/SignProMax-macOS.zip "$stage/check"
codesign --verify --deep --strict "$stage/check/Sign Pro Max.app"
ditto "$stage/check/Sign Pro Max.app" "build/Sign Pro Max.app"
codesign --verify --deep --strict "build/Sign Pro Max.app"
