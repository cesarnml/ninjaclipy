#!/bin/bash
# Draws the DMG window's background from the landing page's own art and fonts, at 1x and 2x.
# The two keys sit under the icon spots in settings.py. Needs Google Chrome.
set -euo pipefail
cd "$(dirname "$0")"
SITE="$(cd ../../site && pwd)"
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
CARDS=$(awk '/<svg width="0"/,/^<\/svg>/' "$SITE/index.html")
cat > "$TMP/dmg.html" <<HTML
<!doctype html><meta charset="utf-8"><base href="file://$SITE/">
<style>
@font-face { font-family: RHD; src: url(rhd-800.woff2); font-weight: 800; }
:root { --red: #d1352a; --deep: #8f1d15; }
* { box-sizing: border-box; margin: 0; }
body { width: 809px; height: 520px; overflow: hidden; position: relative; background: var(--red); color: #fff; font: 800 44px/1 RHD; letter-spacing: -.02em; }
.key { position: absolute; top: 164px; width: 236px; height: 212px; border-radius: 30px; background: linear-gradient(#fff, #f1ecec);
  box-shadow: inset 0 -13px 0 #d8cfcf, 0 13px 0 var(--deep), 0 26px 13px rgba(70, 8, 4, .4); }
.ninja { position: absolute; left: 172px; top: 22px; height: 158px; }
.card { position: absolute; width: 74px; height: 55.5px; filter: drop-shadow(0 5px 4px rgba(70, 8, 4, .45)); }
p { position: absolute; left: 0; right: 0; top: 418px; text-align: center; }
</style>
$CARDS
<div class="key" style="left:83px"></div><div class="key" style="left:488px"></div>
<img class="ninja" src="ninja.webp">
<svg class="card" style="left:334px;top:42px;transform:rotate(-16deg) scale(.72)"><use href="#s1"/></svg>
<svg class="card" style="left:408px;top:26px;transform:rotate(-4deg) scale(.88)"><use href="#s2"/></svg>
<svg class="card" style="left:494px;top:42px;transform:rotate(9deg)"><use href="#s3"/></svg>
<svg class="card" style="left:578px;top:92px;transform:rotate(24deg) scale(1.1)"><use href="#s5"/></svg>
<p>Simply drag</p>
HTML
for s in 1 2; do
  [ $s = 1 ] && out=background.png || out=background@2x.png
  "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --headless=new --user-data-dir="$TMP/chrome" --allow-file-access-from-files \
    --hide-scrollbars --window-size=809,520 --force-device-scale-factor=$s --screenshot="$PWD/$out" "file://$TMP/dmg.html" 2>/dev/null
done
