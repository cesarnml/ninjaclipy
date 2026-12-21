# NinjaClipy

Paste your last N clipboard items at once. Press `⌥⌘3` and the last three things you copied (text, screenshots, files) land in the focused app, oldest first.

- **Shortcuts:** `⌥⌘1` … `⌥⌘9`. Change the modifier from the menu-bar icon (`⌃⌘` and `⌃⌥⌘` are offered).
- **Step aside per app:** menu → "Step aside in <app>" releases the shortcuts while that app is in front. Xcode is on by default, since it uses `⌥⌘1…7` for its inspectors.
- **Local only:** no network code. History lives in memory (last 9 items) and is never written to disk, and clips expire after 30 minutes. Items marked concealed/transient by password managers are skipped.
- **Screenshots:** `⌘⇧3` saves a file and doesn't touch the clipboard. Use `⌃⌘⇧3` to copy the shot to the clipboard so NinjaClipy can see it.
- Your clipboard is left holding the newest item afterwards.

## Build

```bash
./build.sh install     # builds, signs, copies to ~/Applications
open ~/Applications/NinjaClipy.app
```

Grant **Accessibility** when asked (System Settings → Privacy & Security → Accessibility). That permission lets the app press `⌘V` for you. Builds are signed with your Developer ID so the grant survives rebuilds.

Logic self-test: `build/NinjaClipy.app/Contents/MacOS/NinjaClipy --selftest`
