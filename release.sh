#!/bin/bash
# Usage: ./release.sh "What changed" ["Another change" ...]
# Builds, notarizes and staples the app, then publishes it and its Sparkle feed (appcast.xml)
# as a GitHub release. Bump both versions in Info.plist, commit and push first.
#
# Needs: the Developer ID cert, a notarytool keychain profile (NOTARY_PROFILE, default speakit),
# the "ninjaclipy" Sparkle key in the login keychain, and gh logged in.
set -euo pipefail
cd "$(dirname "$0")"
NOTARY_PROFILE="${NOTARY_PROFILE:-speakit}"
REPO=cesarnml/ninjaclipy
APP=build/NinjaClipy.app
OUT=build/release
die() { echo "release: $*" >&2; exit 1; }
info() { /usr/libexec/PlistBuddy -c "Print $1" Info.plist; }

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

echo "notarizing…"
rm -rf "$OUT"; mkdir -p "$OUT"
ditto -c -k --keepParent "$APP" build/notarize.zip
RESULT=$(xcrun notarytool submit build/notarize.zip --keychain-profile "$NOTARY_PROFILE" --wait --output-format json)
rm build/notarize.zip
[[ "$RESULT" == *'"Accepted"'* ]] || die "notarization failed: $RESULT"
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

# A draft until both files are up: installed copies read the feed from the latest release.
printf -- '- %s\n' "$@" > build/notes.md
gh release create "$TAG" --repo "$REPO" --target "$(git rev-parse HEAD)" --draft \
  --title "NinjaClipy $VERSION" --notes-file build/notes.md "$OUT/$NAME.zip" "$OUT/appcast.xml"
gh release edit "$TAG" --repo "$REPO" --draft=false --latest
git fetch -q --tags origin
echo "released $TAG"
