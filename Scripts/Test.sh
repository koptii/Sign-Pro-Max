#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ -n "${1:-}" ]]; then export CPU_FIXTURE="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"; fi
export SIGN_FIXTURE="$(mktemp -d)"
trap 'rm -rf "$SIGN_FIXTURE"' EXIT
(
cd "$SIGN_FIXTURE"
mkdir -p Payload/Demo.app
echo 'int main(void) { return 0; }' > demo.c
xcrun --sdk iphoneos clang -arch arm64 -miphoneos-version-min=17.0 demo.c -o Payload/Demo.app/Demo
mkdir -p Payload/Demo.app/Frameworks/Example.framework
xcrun --sdk iphoneos clang -arch arm64 -miphoneos-version-min=17.0 -dynamiclib demo.c -install_name @rpath/Example.framework/Example -o Payload/Demo.app/Frameworks/Example.framework/Example
openssl req -new -x509 -nodes -newkey rsa:2048 -subj '/CN=Fixture CA' -keyout ca.key -out ca.pem -days 2
openssl req -new -nodes -newkey rsa:2048 -subj '/CN=Fixture Signer' -keyout leaf.key -out leaf.csr
printf "basicConstraints=critical,CA:FALSE\nkeyUsage=critical,digitalSignature\nextendedKeyUsage=codeSigning\n" > signing.cnf
openssl x509 -req -in leaf.csr -CA ca.pem -CAkey ca.key -extfile signing.cnf -set_serial 7 -days 1 -out leaf.pem
openssl x509 -in leaf.pem -outform DER -out leaf.der
openssl pkcs12 -export -in leaf.pem -inkey leaf.key -certfile ca.pem -out test.p12 -passout pass:temporary -keypbe AES-256-CBC -certpbe AES-256-CBC
python3 - <<'PY'
import plistlib, datetime, os
plistlib.dump(dict(CFBundleName='Demo', CFBundleIdentifier='com.example.Demo', CFBundleVersion='1', CFBundleExecutable='Demo', CFBundlePackageType='APPL'),open('Payload/Demo.app/Info.plist','wb'))
plistlib.dump(dict(CFBundleName='Example', CFBundleIdentifier='com.example.Example', CFBundleVersion='1', CFBundleExecutable='Example', CFBundlePackageType='FMWK'),open('Payload/Demo.app/Frameworks/Example.framework/Info.plist','wb'))
plistlib.dump(dict(Name='Fixture', ExpirationDate=datetime.datetime.now()+datetime.timedelta(days=1), TeamIdentifier=['EXAMPLE123'], ApplicationIdentifierPrefix=['EXAMPLE123'], ProvisionedDevices=['test'], DeveloperCertificates=[open('leaf.der','rb').read()], Entitlements={'application-identifier':'EXAMPLE123.com.example.*','com.apple.developer.team-identifier':'EXAMPLE123'}),open('profile.plist','wb'))
profile = plistlib.load(open('profile.plist','rb'))
rights = profile['Entitlements']
rights['keychain-access-groups'] = ['EXAMPLE123.*']
rights['get-task-allow'] = True
rights['com.apple.security.application-groups'] = ['group.example']
for name, pattern in [('test','com.example.*'),('exact',os.environ.get("TEST_TARGET_ID","org.example.Replacement")),('all','*'),('expired','*'),('other','*'),('limited','*')]:
    rights['application-identifier'] = 'EXAMPLE123.' + pattern
    copy = dict(profile)
    if name == 'expired': copy['ExpirationDate'] = datetime.datetime(2020,1,1)
    if name == 'other': copy['DeveloperCertificates'] = [b'different']
    if name == 'limited': copy['Entitlements'] = {'application-identifier':'EXAMPLE123.*'}
    plistlib.dump(copy,open(name+'.plist','wb'))
for name, suffix in [('Demo',''),('Widget','.Widget')]:
    appid='OLDTEAM.com.example.Demo'+suffix
    plistlib.dump({'application-identifier':appid,'keychain-access-groups':[appid],'com.apple.security.application-groups':['group.example']},open(name+'.plist','wb'))
PY
for name in test all exact expired other limited; do
    openssl smime -sign -binary -in "$name.plist" -signer ca.pem -inkey ca.key -outform DER -nodetach -out "$name.mobileprovision"
done
zip -qr Demo.ipa Payload
mkdir -p Payload/Demo.app/PlugIns/Widget.appex
cp Payload/Demo.app/Demo Payload/Demo.app/PlugIns/Widget.appex/Widget
codesign --force -s - --entitlements Demo.plist Payload/Demo.app/Demo
codesign --force -s - --entitlements Widget.plist Payload/Demo.app/PlugIns/Widget.appex/Widget
python3 - <<'PY'
import plistlib
plistlib.dump(dict(CFBundleName='Widget',CFBundleIdentifier='com.example.Demo.Widget',CFBundleVersion='1',CFBundleExecutable='Widget',CFBundlePackageType='XPC!'),open('Payload/Demo.app/PlugIns/Widget.appex/Info.plist','wb'))
PY
zip -qr Widget.ipa Payload
)
swift test --package-path Engine --scratch-path build/package
cd "$SIGN_FIXTURE"
unzip -qo signed.ipa -d result
# The temporary CA is not an Apple authority. Verify integrity against explicit fixture IDs.
codesign --verify --strict -R="identifier com.example.Example" result/Payload/Demo.app/Frameworks/Example.framework
codesign --verify --strict -R="identifier com.example.Demo" result/Payload/Demo.app
codesign -d --entitlements - result/Payload/Demo.app | grep -q EXAMPLE123.com.example.Demo

unzip -qo custom.ipa -d custom
codesign --verify --strict -R="identifier com.example.New.Widget" custom/Payload/Demo.app/PlugIns/Widget.appex
codesign --verify --strict -R="identifier com.example.New" custom/Payload/Demo.app
codesign -d --entitlements - custom/Payload/Demo.app | grep -q group.example
unzip -qo exact.ipa -d exact
codesign --verify --strict -R="identifier ${TEST_TARGET_ID:-org.example.Replacement}" exact/Payload/*.app
codesign -d --entitlements - exact/Payload/*.app | grep -Fq "EXAMPLE123.${TEST_TARGET_ID:-org.example.Replacement}"
echo "Verified signed app, framework, extension and replacement ID."
