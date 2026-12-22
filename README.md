# NinjaClipy

**Take a few screenshots, paste them all at once.**

Made for AI chats like Claude, Codex and ChatGPT. Shots land oldest first.

- **Copy screenshots as you go.** Use `⌥⌘4` (selection) or `⌥⌘3` (whole screen), or macOS's own copy keys (`⌃⌘⇧4`, `⌃⌘⇧3`). Any copied image counts. A small toast shows each shot with the running count; click ✕ to drop a bad one.
- **Paste the batch with `⌥⌘V`.** NinjaClipy puts every shot since your last paste on the clipboard as files, oldest first. Press `⌘V` in Claude, Codex or ChatGPT and they all land. Press `⌥⌘V` again with no new shots to paste the same batch somewhere else.
- **Nothing to manage.** Shots live in NinjaClipy's own folder (`~/Library/Application Support/NinjaClipy/Shelf`) and are deleted after 24 hours. Your Screenshots folder is never touched.
- **Your screenshots stay on your Mac.** NinjaClipy goes online only to ask GitHub for a new version once a day (turn off Check Daily in the menu to stop that). Copies marked concealed by password managers are skipped, and text is ignored.

## Install
Download the zip from the [latest release](https://github.com/cesarnml/ninjaclipy/releases/latest), unzip it and drag NinjaClipy to Applications. Needs macOS 13 or later. Later versions install from the menu.

## Permissions
A welcome window on first launch offers both, each with one button, and shows a ✓ once macOS has it. Reopen it from the menu: Set Up….
- **Screen & System Audio Recording**, for `⌥⌘3`/`⌥⌘4`. Not needed if you use macOS's own copy keys.
- **Accessibility**, only if you turn on "Press ⌘V for Me", so `⌥⌘V` pastes in one step.

## Menu
Batch and shelf counts, Paste Batch, Screenshot Keys on/off, Press ⌘V for Me, Step Aside in <app> (frees the shortcuts while that app is in front; Xcode is on by default), Launch at Login, Clear Shelf, Set Up…, Check for Updates….

## Build

```bash
./build.sh install     # builds, signs, copies to ~/Applications
open ~/Applications/NinjaClipy.app
```

The first build downloads [Sparkle](https://sparkle-project.org) (updates) into `build/`. Builds are signed with your Developer ID, if you have one, so permission grants survive rebuilds.

Release (maintainer): bump both versions in `Info.plist`, commit, push, then `./release.sh "What changed" "Another change"`. It notarizes the app and publishes it with its update feed as a GitHub release.

Logic self-test: `build/NinjaClipy.app/Contents/MacOS/NinjaClipy --selftest`

## License
[MIT](LICENSE)
