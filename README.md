# NinjaClipy

Take a few screenshots, then paste them all into your AI chat at once, oldest first.

- **Copy screenshots as you go.** Use `⌥⌘4` (selection) or `⌥⌘3` (whole screen), or macOS's own copy keys (`⌃⌘⇧4`, `⌃⌘⇧3`). Any copied image counts. A small toast shows each shot with the running count; click ✕ to drop a bad one.
- **Paste the batch with `⌥⌘V`.** NinjaClipy puts every shot since your last paste on the clipboard as files, oldest first. Press `⌘V` in Claude, Codex or ChatGPT and they all land. Press `⌥⌘V` again with no new shots to paste the same batch somewhere else.
- **Nothing to manage.** Shots live in NinjaClipy's own folder (`~/Library/Application Support/NinjaClipy/Shelf`) and are deleted after 24 hours. Your Screenshots folder is never touched.
- **Local only:** no network code. Copies marked concealed by password managers are skipped, and text is ignored.

## Permissions
A welcome window on first launch offers both, each with one button, and shows a ✓ once macOS has it. Reopen it from the menu: Set Up….
- **Screen & System Audio Recording**, for `⌥⌘3`/`⌥⌘4`. Not needed if you use macOS's own copy keys.
- **Accessibility**, only if you turn on "Press ⌘V for Me", so `⌥⌘V` pastes in one step.

## Menu
Batch and shelf counts, Paste Batch, Screenshot Keys on/off, Press ⌘V for Me, Step Aside in <app> (frees the shortcuts while that app is in front; Xcode is on by default), Launch at Login, Clear Shelf, Set Up….

## Build

```bash
./build.sh install     # builds, signs, copies to ~/Applications
open ~/Applications/NinjaClipy.app
```

Builds are signed with your Developer ID so permission grants survive rebuilds.

Logic self-test: `build/NinjaClipy.app/Contents/MacOS/NinjaClipy --selftest`

## License
[MIT](LICENSE)
