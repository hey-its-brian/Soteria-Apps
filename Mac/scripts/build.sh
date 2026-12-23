#!/usr/bin/env bash
# Generates the Xcode project and builds Soteria.app into ./build.
# Pass --install to also copy it to /Applications and open it. An older copy goes to the Trash.
set -euo pipefail

cd "$(dirname "$0")/.."
xcodegen generate --quiet
xcodebuild -project Soteria.xcodeproj -scheme Soteria -configuration Release -destination "generic/platform=macOS" \
  -derivedDataPath build/DerivedData -quiet build
app=build/DerivedData/Build/Products/Release/Soteria.app
echo "Built $PWD/$app"

if [[ "${1:-}" == "--install" ]]; then
  pkill -x Soteria 2>/dev/null || true
  if [[ -e /Applications/Soteria.app ]]; then
    mv /Applications/Soteria.app "$HOME/.Trash/Soteria $(date +%Y-%m-%d-%H%M%S).app"
  fi
  ditto "$app" /Applications/Soteria.app
  open /Applications/Soteria.app
  echo "Installed and opened /Applications/Soteria.app"
fi
