#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
icons=.build/Zas.iconset
mkdir -p "$icons"
for size in 16 32 128 256 512; do
  for scale in 1 2; do
    suffix=""
    if [[ "$scale" == 2 ]]; then suffix="@2x"; fi
    sips -Z "$((size * scale))" Assets/Zas.png --out "$icons/icon_${size}x${size}${suffix}.png" >/dev/null
  done
done
iconutil -c icns "$icons" -o .build/Zas.icns
