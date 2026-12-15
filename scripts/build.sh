#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/toolchain.sh
xcrun swift build -c release
bin="$(xcrun swift build -c release --show-bin-path)"
dest="${1:-$PWD/dist}"
app="$dest/OpenSkydive.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" .build/OpenSkydive.iconset
xcrun swift -module-cache-path "$CLANG_MODULE_CACHE_PATH" scripts/icon.swift .build/OpenSkydive.iconset
iconutil -c icns .build/OpenSkydive.iconset -o "$app/Contents/Resources/OpenSkydive.icns"
cp Resources/Info.plist "$app/Contents/"
cp Resources/Canopy.svg Resources/MenuBar.svg Resources/dexter_bridge.py Resources/qwen_bridge.py LICENSE "$app/Contents/Resources/"
install -m 755 "$bin/OpenSkydive" "$app/Contents/MacOS/OpenSkydive"
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign "${SIGN_IDENTITY:--}" --timestamp=none "$app"
codesign --verify --strict "$app"
echo "$app"
