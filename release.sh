#!/bin/bash
# Usage: ./release.sh [--beta] "What changed" ["Another change" ...]
#        ./release.sh --promote        (makes the current beta the latest release)
# Builds, notarizes and staples the app, then publishes it as a GitHub release: a DMG to download,
# plus the zip and feed (appcast.xml) that installed copies update from. Then points the Homebrew
# cask at the DMG. Bump both versions in Info.plist, commit and push first.
# --beta: a pre-release, only on its own GitHub page. The site's download, installed copies and Homebrew
# stay on the last release until --promote.
#
# Needs: the Developer ID cert, a notarytool keychain profile (NOTARY_PROFILE, default speakit),
# the "ninjaclipy" Sparkle key in the login keychain, uv, and gh logged in.
set -euo pipefail
cd "$(dirname "$0")"
NOTARY_PROFILE="${NOTARY_PROFILE:-speakit}"
REPO=cesarnml/ninjaclipy
APP=build/NinjaClipy.app
OUT=build/release
die() { echo "release: $*" >&2; exit 1; }
# Uploads time out on a slow connection: try again before giving up.
again() { local n; for n in 1 2 3 4; do "$@" && return; echo "release: try $n didn't work" >&2; sleep 5; done; return 1; }
info() { /usr/libexec/PlistBuddy -c "Print $1" Info.plist; }

# Homebrew: brew tap cesarnml/ninjaclipy; brew trust cesarnml/ninjaclipy; brew install --cask ninjaclipy
# Points the cask at the DMG that's on the release.
cask() {
  local v tap=build/homebrew-ninjaclipy dl=build/cask-dmg
  v=$(info CFBundleShortVersionString)
  rm -rf "$tap" "$dl"
  if again gh release download "v$v" --repo "$REPO" --pattern NinjaClipy.dmg --dir "$dl" --clobber \
    && gh repo clone cesarnml/homebrew-ninjaclipy "$tap" -- -q; then
    mkdir -p "$tap/Casks"
    sed -e "s/@VERSION@/$v/" -e "s/@SHA@/$(shasum -a 256 "$dl/NinjaClipy.dmg" | cut -d' ' -f1)/" assets/ninjaclipy.rb > "$tap/Casks/ninjaclipy.rb"
    git -C "$tap" add Casks/ninjaclipy.rb
    git -C "$tap" commit -qm "NinjaClipy $v" && git -C "$tap" push -q && echo "Homebrew cask is at $v"
  else
    echo "release: the Homebrew cask wasn't updated" >&2
  fi
}

BETA=
if [ "${1:-}" = --beta ]; then BETA=1; shift; fi
if [ "${1:-}" = --promote ]; then
  gh release edit "v$(info CFBundleShortVersionString)" --repo "$REPO" --prerelease=false --latest
  cask
  exit
fi
[ $# -gt 0 ] || die 'say what changed: ./release.sh "Fixed X"'
VERSION=$(info CFBundleShortVersionString)
BUILD=$(info CFBundleVersion)
TAG="v$VERSION"
[ "$(git branch --show-current)" = main ] || die "not on main"
[ -z "$(git status --porcelain)" ] || die "uncommitted changes"
git fetch -q --tags origin main
[ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ] || die "main isn't pushed"
[ -z "$(git tag -l "$TAG")" ] || die "$TAG already exists; bump the version in Info.plist"
# Sparkle compares build numbers, so a release that forgets to raise it would never be offered.
LAST=$(git describe --tags --abbrev=0 --match 'v*' 2>/dev/null || true)
if [ -n "$LAST" ]; then
  mkdir -p build
  git show "$LAST:Info.plist" > build/last.plist
  [ "$BUILD" -gt "$(/usr/libexec/PlistBuddy -c 'Print CFBundleVersion' build/last.plist)" ] \
    || die "CFBundleVersion must be higher than in $LAST"
fi

./build.sh
BIN=build/Sparkle-$(sed -n 's/^SPARKLE_VERSION=//p' build.sh)/bin
[ "$("$BIN/generate_keys" --account ninjaclipy -p)" = "$(info SUPublicEDKey)" ] \
  || die "SUPublicEDKey doesn't match the key in the keychain"
[[ "$(codesign -dvv "$APP" 2>&1)" == *"Authority=Developer ID Application"* ]] || die "not signed with Developer ID"
codesign --verify --deep --strict "$APP"
"$APP/Contents/MacOS/NinjaClipy" --selftest >/dev/null || die "self-test failed"

notarize() {
  local result
  result=$(again xcrun notarytool submit "$1" --keychain-profile "$NOTARY_PROFILE" --wait --output-format json) || die "couldn't reach Apple"
  [[ "$result" == *'"Accepted"'* ]] || die "notarization failed: $result"
}
echo "notarizing…"
rm -rf "$OUT"; mkdir -p "$OUT"
ditto -c -k --keepParent "$APP" build/notarize.zip
notarize build/notarize.zip
rm build/notarize.zip
xcrun stapler staple -q "$APP"
spctl --assess --type execute "$APP"

NAME="NinjaClipy-$VERSION"
ditto -c -k --sequesterRsrc --keepParent "$APP" "$OUT/$NAME.zip"
{ echo "<ul>"; for n in "$@"; do
    printf '<li>%s</li>\n' "$(printf '%s' "$n" | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g')"; done; echo "</ul>"; } > "$OUT/$NAME.html"
"$BIN/generate_appcast" --account ninjaclipy --maximum-deltas 0 --embed-release-notes \
  --link "https://github.com/$REPO" \
  --download-url-prefix "https://github.com/$REPO/releases/download/$TAG/" "$OUT"
grep -q 'sparkle:edSignature' "$OUT/appcast.xml" || die "the appcast isn't signed"

# The download for people: drag the app to Applications. The window's art is in assets/dmg.
DMG=build/NinjaClipy.dmg
rm -f "$DMG"
uvx --quiet --from 'dmgbuild==2.0.0' dmgbuild -s assets/dmg/settings.py -D app="$APP" NinjaClipy "$DMG" >/dev/null \
  || die "couldn't make the DMG"
codesign --sign "$(security find-identity -v -p codesigning | grep "Developer ID Application" | head -1 | awk '{print $2}')" --timestamp "$DMG"
notarize "$DMG"
xcrun stapler staple -q "$DMG"

# A draft until all files are up: installed copies read the feed from the latest release.
printf -- '- %s\n' "$@" > build/notes.md
gh release create "$TAG" --repo "$REPO" --target "$(git rev-parse HEAD)" --draft \
  --title "NinjaClipy $VERSION" --notes-file build/notes.md
for f in "$DMG" "$OUT/$NAME.zip" "$OUT/appcast.xml"; do
  again gh release upload "$TAG" --repo "$REPO" --clobber "$f" || die "couldn't upload $f; the release is still a draft"
done
if [ -n "$BETA" ]; then gh release edit "$TAG" --repo "$REPO" --draft=false --prerelease
else gh release edit "$TAG" --repo "$REPO" --draft=false --latest; fi
git fetch -q --tags origin
echo "released $TAG"

if [ -n "$BETA" ]; then echo "Homebrew waits for --promote"; else cask; fi
