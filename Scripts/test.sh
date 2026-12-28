#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
swiftc -O -module-cache-path .build/cache Core/Rules.swift Helper/Store.swift Tests/main.swift -o .build/tests
.build/tests
python3 Tests/filter_source.py
python3 Scripts/extensions.py
python3 Tests/extensions.py
swiftc -module-cache-path .build/cache Tests/WebKit.swift -o .build/webkit
.build/webkit
if [[ "${TEST_RENDERING:-0}" == 1 ]]; then
  swiftc -module-cache-path .build/cache Tests/Rendering.swift -o .build/render
  .build/render
fi
swiftc -module-cache-path .build/cache -parse-as-library Core/Rules.swift ReederFilter/Policy.swift Tests/Reeder.swift -o .build/reeder-tests
.build/reeder-tests
swiftc -module-cache-path .build/cache -parse-as-library App/ChromePackage.swift Tests/ChromeSetup.swift -o .build/chrome-tests
.build/chrome-tests
