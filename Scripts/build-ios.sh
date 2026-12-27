#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
icon=.build/Mobile.xcassets/AppIcon.appiconset
mkdir -p "$icon"
echo '{"info":{"author":"xcode","version":1}}' > .build/Mobile.xcassets/Contents.json
echo '{"images":[{"filename":"Icon.png","idiom":"universal","platform":"ios","size":"1024x1024"}],"info":{"author":"xcode","version":1}}' > "$icon/Contents.json"
sips -c 1024 1024 -s format jpeg -s formatOptions best Assets/Zas.png --out .build/Mobile.jpg >/dev/null
sips -s format png .build/Mobile.jpg --out "$icon/Icon.png" >/dev/null
python3 Scripts/extensions.py
xcodegen generate --spec project-ios.yml
case "${1:---simulator}" in
  --simulator) sdk=iphonesimulator; options=() ;;
  --device)
    sdk=iphoneos
    team=${DEVELOPMENT_TEAM:-$(cat .signing.local 2>/dev/null || true)}
    [[ "$team" =~ ^[A-Z0-9]{10}$ ]] || { echo "Set DEVELOPMENT_TEAM to your Apple team ID."; exit 1; }
    options=(DEVELOPMENT_TEAM="$team" -allowProvisioningUpdates) ;;
  *) echo "Usage: Scripts/build-ios.sh [--simulator|--device]"; exit 2 ;;
esac
xcodebuild -quiet -project ZasMobile.xcodeproj -scheme ZasMobile -configuration Release \
  -sdk "$sdk" -destination "generic/platform=$([[ $sdk == iphoneos ]] && echo iOS || echo 'iOS Simulator')" \
  -derivedDataPath "$PWD/.build/mobile" ${options[@]+"${options[@]}"} build
app=.build/mobile/Build/Products/Release-$sdk/ZasMobile.app
plugin="$app/PlugIns/MobileBlocker.appex"
reader="$app/PlugIns/MobileReader.appex"
test -x "$reader/MobileReader"
cmp dist/blockerList.json "$app/blockerList.json"
cmp dist/blockerList.json "$reader/blockerList.json"
cmp dist/blockerList.json "$plugin/blockerList.json"
cmp Rules/domains.txt "$app/domains.txt"
test "$(plutil -extract CFBundleIdentifier raw "$plugin/Info.plist")" = "$(plutil -extract CFBundleIdentifier raw "$app/Info.plist").safari"
test -x "$plugin/MobileBlocker"
if [[ "$sdk" == iphoneos ]]; then
  codesign --verify --deep --strict "$app"
  test -s "$plugin/embedded.mobileprovision"
  test -s "$reader/embedded.mobileprovision"
fi
echo "$app"
