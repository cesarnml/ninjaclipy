#!/bin/bash
# Usage: ./build.sh [install]   (install copies the app to /Applications)
# Fetches Sparkle (the update framework) once into build/, checked against a pinned hash.
set -euo pipefail
cd "$(dirname "$0")"
APP=build/NinjaClipy.app
SPARKLE_VERSION=2.11.0
SPARKLE_SHA256=34940e60a4f8a0b1c3bcbb8a6ecc15a0708b55d0b667e9a3bfc732df354bb89e
SPARKLE=build/Sparkle-$SPARKLE_VERSION

if [ ! -d "$SPARKLE" ]; then
  mkdir -p build
  curl -fsSL -o "$SPARKLE.tar.xz" \
    "https://github.com/sparkle-project/Sparkle/releases/download/$SPARKLE_VERSION/Sparkle-$SPARKLE_VERSION.tar.xz"
  echo "$SPARKLE_SHA256  $SPARKLE.tar.xz" | shasum -a 256 -c - >/dev/null
  rm -rf "$SPARKLE.tmp"; mkdir "$SPARKLE.tmp"
  tar -xJf "$SPARKLE.tar.xz" -C "$SPARKLE.tmp"
  mv "$SPARKLE.tmp" "$SPARKLE"; rm "$SPARKLE.tar.xz"
fi

rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Frameworks"
# Universal, and built for the macOS version Info.plist promises (swiftc defaults to this Mac's).
MIN=$(/usr/libexec/PlistBuddy -c 'Print LSMinimumSystemVersion' Info.plist)
pids=()
for arch in arm64 x86_64; do
  swiftc -O -wmo -swift-version 5 -target "$arch-apple-macos$MIN" -F "$SPARKLE" -framework Sparkle \
    -Xlinker -rpath -Xlinker @executable_path/../Frameworks \
    Sources/*.swift -o "build/NinjaClipy-$arch" & pids+=($!)
done
for p in "${pids[@]}"; do wait "$p"; done
lipo -create build/NinjaClipy-arm64 build/NinjaClipy-x86_64 -output "$APP/Contents/MacOS/NinjaClipy"
rm build/NinjaClipy-arm64 build/NinjaClipy-x86_64

cp Info.plist "$APP/Contents/Info.plist"
cp assets/MenuBarIconTemplate.png assets/MenuBarIconTemplate@2x.png assets/NinjaPeek.png assets/NinjaPeek@2x.png assets/Ninja.png assets/Ninja@2x.png assets/NinjaThumbs.png assets/NinjaThumbs@2x.png assets/NinjaPockets.png assets/NinjaPockets@2x.png \
  assets/WelcomeNinja.png assets/WelcomeNinja@2x.png assets/PillRed.png assets/PillRed@2x.png assets/PillBlue.png assets/PillBlue@2x.png \
  assets/WelcomePaste.png assets/WelcomePaste.mp4 assets/WelcomeDragAndDrop.png assets/WelcomeDragAndDrop.mp4 "$APP/Contents/Resources/"
# App icon: Icon Composer file -> Assets.car + AppIcon.icns (macOS masks and shades it itself).
xcrun actool --compile "$APP/Contents/Resources" --platform macosx --minimum-deployment-target "$MIN" \
  --app-icon AppIcon --output-partial-info-plist /dev/null assets/AppIcon.icon >/dev/null
# Run twice at once, actool can make nothing and still say it's fine.
[ -s "$APP/Contents/Resources/AppIcon.icns" ] && [ -s "$APP/Contents/Resources/Assets.car" ] || { echo "build: no app icon; try again" >&2; exit 1; }
FW="$APP/Contents/Frameworks/Sparkle.framework"
ditto "$SPARKLE/Sparkle.framework" "$FW"
rm -rf "$FW/XPCServices" "$FW/Versions/B/XPCServices"  # only sandboxed apps need these

# A stable signing identity keeps the Accessibility grant across rebuilds.
identity() { security find-identity -v -p codesigning | grep "$1" | head -1 | awk '{print $2}' || true; }
ID=$(identity "Developer ID Application"); [ -n "$ID" ] || ID=$(identity "Apple Development")
# Hardened runtime needs a team ID to load Sparkle, so ad-hoc builds go without it.
SIGN=(codesign --force --sign "${ID:--}"); [ -z "$ID" ] || SIGN+=(--options runtime)
# Inside out; Sparkle's docs say not to use --deep.
"${SIGN[@]}" "$FW/Versions/B/Autoupdate"
"${SIGN[@]}" "$FW/Versions/B/Updater.app"
"${SIGN[@]}" "$FW"
"${SIGN[@]}" "$APP"
echo "built $APP (signed with ${ID:-ad-hoc})"
if [ "${1:-}" = "install" ]; then
  # Not ~/Applications: on macOS 27, menu bar managers such as Hidden Bar can't keep an icon visible from there.
  rm -rf /Applications/NinjaClipy.app
  cp -R "$APP" /Applications/ && echo "installed /Applications/NinjaClipy.app"
fi
