#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
Scripts/icons.sh
python3 Scripts/extensions.py
mkdir -p .build/ZasChrome
unzip -oq dist/chrome.zip -d .build/ZasChrome
xcodegen generate
if [[ -z "${DEVELOPMENT_TEAM+x}" && -f .signing.local ]]; then
  DEVELOPMENT_TEAM=$(cat .signing.local)
fi
if [ -z "${DEVELOPMENT_TEAM:-}" ]; then
  # A local test package must never compete with a signed Safari installation.
  bundle_id=org.addblocker.adhoc
  set -- CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM=""
else
  [[ "$DEVELOPMENT_TEAM" =~ ^[A-Z0-9]{10}$ ]] || { echo "Invalid team ID" >&2; exit 1; }
  bundle_id=org.addblocker.local
  set -- DEVELOPMENT_TEAM="$DEVELOPMENT_TEAM" CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="Apple Development"
fi
xcodebuild -quiet -project Zas.xcodeproj -scheme Zas -configuration Release \
  ZAS_BUNDLE_ID="$bundle_id" REGISTER_WITH_LAUNCH_SERVICES=NO \
  -derivedDataPath "$PWD/.build/xcode" -destination 'platform=macOS' "$@" build
app=.build/xcode/Build/Products/Release/Zas.app
test -x "$app/Contents/MacOS/AddBlockerHelper"
test "$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")" = "$bundle_id"
test "$(plutil -extract CFBundleIdentifier raw "$app/Contents/PlugIns/ZasSafari.appex/Contents/Info.plist")" = "$bundle_id.safari"
for bundle in "$app" "$app/Contents/PlugIns/ZasSafari.appex"; do
  test "$(plutil -extract CFBundleIconFile raw "$bundle/Contents/Info.plist")" = Zas.icns
done
test -f "$app/Contents/Resources/Zas.icns"
test -f "$app/Contents/PlugIns/ZasSafari.appex/Contents/Resources/Zas.icns"
for file in easylist.txt manifest.json rules.json hide.css elcomercio.css lahora.css icon{16,32,48,128}.png; do
  cmp "dist/chrome/$file" "$app/Contents/Resources/ZasChrome/$file"
done
test "$(ls -A "$app/Contents/Resources/ZasChrome" | wc -l)" -eq 10
test -f "$app/Contents/Library/LaunchDaemons/org.addblocker.local.helper.plist"
test -f "$app/Contents/PlugIns/ZasSafari.appex/Contents/Resources/blockerList.json"
otool -L "$app/Contents/PlugIns/ZasSafari.appex/Contents/MacOS/ZasSafari" | grep 'AppKit.framework' >/dev/null
codesign --verify --deep --strict "$app"
if [ -n "${DEVELOPMENT_TEAM:-}" ]; then
  verify_team() {
    codesign --verify --strict -R="anchor apple generic and identifier \"$2\" and certificate leaf[subject.OU] = \"$DEVELOPMENT_TEAM\"" "$1"
  }
  verify_team "$app" org.addblocker.local
  verify_team "$app/Contents/MacOS/AddBlockerHelper" org.addblocker.local.helper
  verify_team "$app/Contents/PlugIns/ZasSafari.appex" org.addblocker.local.safari
fi
ditto -c -k --norsrc --noextattr --keepParent "$app" dist/Zas.zip
(cd dist && shasum -a 256 Zas.zip chrome.zip firefox.zip > SHA256SUMS)
