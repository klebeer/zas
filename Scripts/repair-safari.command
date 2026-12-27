#!/bin/bash
# Remove only this project's Xcode products from the per-user plug-in registry.
set -euo pipefail
cd "$(dirname "$0")/.."
app=/Applications/Zas.app
installed="$app/Contents/PlugIns/ZasSafari.appex"
identifier=org.addblocker.local.safari
codesign --verify --deep --strict -R='anchor apple generic and identifier "org.addblocker.local"' "$app"
codesign --verify --strict -R="anchor apple generic and identifier \"$identifier\"" "$installed"
products="$PWD/.build/xcode/Build/Products"
entries=$(pluginkit -m -A -D -v -i "$identifier")
changed=0
for config in Debug Release; do
  for relative in AddBlocker.app/Contents/PlugIns/LocalSafari.appex Zas.app/Contents/PlugIns/ZasSafari.appex; do
    candidate="$products/$config/$relative"
    if [[ -d "$candidate" && ! "$candidate" -ef "$installed" ]] && grep -Fq "$candidate" <<<"$entries"; then
      pluginkit -r "$candidate"
      changed=1
    fi
  done
done
if [[ "$changed" == 1 ]] || ! grep -Fq "$installed" <<<"$entries"; then
  pluginkit -a "$installed"
fi
pluginkit -m -v -i "$identifier"
