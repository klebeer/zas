#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/ZasChrome
Scripts/icons.sh
python3 Scripts/extensions.py
unzip -oq dist/chrome.zip -d .build/ZasChrome
export REEDER_HOST_ID=org.addblocker.local
options=()
case "${1:-}" in
  --check)
    export REEDER_HOST_ID=org.addblocker.check
    options=(CODE_SIGNING_ALLOWED=NO)
    output=.build/reeder-check ;;
  ""|--provision)
    if [[ -z "${DEVELOPMENT_TEAM:-}" && -f .signing.local ]]; then
      DEVELOPMENT_TEAM=$(cat .signing.local)
    fi
    [[ "${DEVELOPMENT_TEAM:-}" =~ ^[A-Z0-9]{10}$ ]] || { echo "Set DEVELOPMENT_TEAM to your Apple team ID." >&2; exit 1; }
    options=(DEVELOPMENT_TEAM="$DEVELOPMENT_TEAM" CODE_SIGN_STYLE=Automatic)
    if [[ "${1:-}" == --provision ]]; then options+=(-allowProvisioningUpdates); fi
    output=.build/reeder ;;
  *) echo "Usage: Scripts/build-reeder.sh [--check|--provision]" >&2; exit 2 ;;
esac
xcodegen generate --spec project-reeder.yml
xcodebuild -quiet -project ZasReeder.xcodeproj -scheme Zas -configuration Release \
    -destination 'platform=macOS' -derivedDataPath "$PWD/$output" REGISTER_WITH_LAUNCH_SERVICES=NO \
    "${options[@]}" build
app="$output/Build/Products/Release/Zas.app"
id=$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")
provider="$app/Contents/Library/SystemExtensions/$id.reeder.systemextension"
test -x "$provider/Contents/MacOS/$id.reeder"
cmp Rules/domains.txt "$provider/Contents/Resources/domains.txt"
test "$(plutil -extract CFBundleIdentifier raw "$provider/Contents/Info.plist")" = "$id.reeder"
if [[ "${1:-}" == --check ]]; then
  echo "Unsigned layout check passed. Do not install this test bundle."
  exit 0
fi
for bundle in "$app" "$provider"; do
  test -s "$bundle/Contents/embedded.provisionprofile"
  codesign --verify --strict --deep -R="anchor apple generic and certificate leaf[subject.OU] = \"$DEVELOPMENT_TEAM\"" "$bundle"
done
swift Tests/ReederSigning.swift "$provider"
echo "Signed Reeder build at $app"
