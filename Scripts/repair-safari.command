#!/bin/bash
# Remove only this project's Xcode products from the per-user plug-in registry.
set -euo pipefail
cd "$(dirname "$0")/.."
app=/Applications/Zas.app
installed="$app/Contents/PlugIns/ZasSafari.appex"
identifier=org.addblocker.local.safari
codesign --verify --deep --strict -R='anchor apple generic and identifier "org.addblocker.local"' "$app"
codesign --verify --strict -R="anchor apple generic and identifier \"$identifier\"" "$installed"
entries=$(pluginkit -m -A -D -v -i "$identifier")
changed=0
for products in "$PWD"/.build/{xcode,reeder}/Build/Products/{Debug,Release} \
  "$PWD"/.build/{xcode,reeder}/Build/Intermediates.noindex/ArchiveIntermediates/Zas/InstallationBuildProductsLocation/Applications; do
  for relative in AddBlocker.app/Contents/PlugIns/LocalSafari.appex Zas.app/Contents/PlugIns/ZasSafari.appex; do
    candidate="$products/$relative"
    if [[ ! "$candidate" -ef "$installed" ]] && grep -Fq "$candidate" <<<"$entries"; then
      pluginkit -r "$candidate"
      changed=1
    fi
  done
done
if [[ "$changed" == 1 ]] || ! grep -Fq "$installed" <<<"$entries"; then
  pluginkit -a "$installed"
fi
pluginkit -m -v -i "$identifier"
