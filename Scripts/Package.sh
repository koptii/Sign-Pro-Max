#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
xcodebuild -project SignProMax.xcodeproj -scheme SignProMax -configuration Release -destination 'generic/platform=iOS' -derivedDataPath build/device CODE_SIGNING_ALLOWED=NO build
stage="$(mktemp -d "$PWD/build/stage.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
mkdir "$stage/Payload"
app="$stage/Payload/SignProMax.app"
ditto --noextattr --norsrc build/device/Build/Products/Release-iphoneos/SignProMax.app "$app"
for item in "$app"/Frameworks/*.framework "$app"; do
    if codesign -d "$item" 2>/dev/null; then codesign --remove-signature "$item"; fi
    if codesign -d "$item" 2>/dev/null; then exit 1; fi
done
xcrun strip -S -x "$app/SignProMax"
(cd "$stage" && zip -qry -X SignProMax-unsigned.ipa Payload -x "*/_CodeSignature/*")
python3 - "$stage/SignProMax-unsigned.ipa" <<'PY'
import plistlib,sys,zipfile
with zipfile.ZipFile(sys.argv[1]) as z:
    assert z.testzip() is None
    root='Payload/SignProMax.app/'
    info=plistlib.loads(z.read(root+'Info.plist'))
    assert info['CFBundleIdentifier']=='com.koptii.SignProMax'
    assert info['MinimumOSVersion']=='17.0'
    assert info['CFBundleSupportedPlatforms']==['iPhoneOS']
    assert root+'Frameworks/OpenSSL.framework/OpenSSL' in z.namelist()
    for name in z.namelist():
        assert not any(x in name.lower() for x in ('_codesignature','.mobileprovision','.p12','.pfx','.pem','.key','.appex')),name
        assert b'/Users/' not in z.read(name),name
    print(info['CFBundleIdentifier'],info['CFBundleShortVersionString'],info['CFBundleVersion'],info['MinimumOSVersion'])
PY
mv "$stage/SignProMax-unsigned.ipa" build/
shasum -a 256 build/SignProMax-unsigned.ipa
