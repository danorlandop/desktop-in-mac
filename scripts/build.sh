#!/bin/bash
# Builds "build/Desktop in Mac.app".
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release --product DesktopInMac
app="build/Desktop in Mac.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp App/Info.plist "$app/Contents/Info.plist"
cp "$(swift build -c release --show-bin-path)/DesktopInMac" "$app/Contents/MacOS/DesktopInMac"
strip -x "$app/Contents/MacOS/DesktopInMac"
codesign --force --sign - "$app"
echo "Built $app"
