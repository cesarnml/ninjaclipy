#!/bin/bash
# Usage: ./build.sh [install]   (install copies the app to ~/Applications)
set -euo pipefail
cd "$(dirname "$0")"
APP=build/NinjaClipy.app
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS"
swiftc -O -swift-version 5 Sources/main.swift -o "$APP/Contents/MacOS/NinjaClipy"
cp Info.plist "$APP/Contents/Info.plist"
# A stable signing identity keeps the Accessibility grant across rebuilds.
ID=$(security find-identity -v -p codesigning | grep -E "Developer ID Application|Apple Development" | head -1 | awk '{print $2}' || true)
codesign --force --options runtime --sign "${ID:--}" "$APP"
echo "built $APP (signed with ${ID:-ad-hoc})"
if [ "${1:-}" = "install" ]; then
  mkdir -p ~/Applications; rm -rf ~/Applications/NinjaClipy.app
  cp -R "$APP" ~/Applications/ && echo "installed ~/Applications/NinjaClipy.app"
fi
