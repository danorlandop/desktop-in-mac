#!/bin/bash
# Builds the app, installs it in Applications and opens it.
set -euo pipefail
cd "$(dirname "$0")/.."

if ! xcode-select -p >/dev/null 2>&1; then
    echo "Apple's Command Line Tools are needed. Run: xcode-select --install"
    echo "When that finishes, run this script again."
    exit 1
fi

./scripts/build.sh

destination="/Applications"
if [ ! -w "$destination" ]; then
    destination="$HOME/Applications"
    mkdir -p "$destination"
fi

pkill -x DesktopInMac && sleep 1 || true
rm -rf "$destination/Desktop in Mac.app"
cp -R "build/Desktop in Mac.app" "$destination/"

# macOS ties the permission to the exact build, so an old one no longer works.
tccutil reset Accessibility io.github.danorlandop.desktop-in-mac >/dev/null 2>&1 || true

open "$destination/Desktop in Mac.app"
echo "Installed in $destination. Turn on Desktop in Mac when macOS asks for Accessibility access."
