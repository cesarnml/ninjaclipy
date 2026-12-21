# NinjaClipy handoff (2026-12-21)

Pick up from here in a fresh session. Read this, then `README.md` and `Sources/main.swift` (one file, about 350 lines).

## State
- **0.1.1**, committed on `main` in `~/code/ninjaclipy`. No remote, nothing pushed, no release.
- Installed at `~/Applications/NinjaClipy.app` and running. Build with `./build.sh install` (signs with the user's Developer ID, so permission grants survive rebuilds). Self-test: `build/NinjaClipy.app/Contents/MacOS/NinjaClipy --selftest` (14 checks, all pass).
- Menu-bar app. `⌥⌘1…9` pastes the last N clipboard items, oldest first, by rewriting the pasteboard and posting synthetic `⌘V`. Modifier is configurable, per-app "step aside" list (Xcode on by default), launch at login.
- History: in memory only, 9 items, 25 MB per clip, 200 MB total, 30-minute expiry, concealed/transient items skipped, polls every 0.15s. The clipboard is restored to its prior contents afterwards.
- Clipboard watching is **confirmed working** (menu count went 3 → 4 in the user's screenshots).
- **The real paste has never been run.** It needs the permission below.

## The permission problem (the open issue)
- Posting `⌘V` needs the Accessibility permission. On macOS 27.3 that now lives under **Privacy & Security → System & App Protection Override** (not the Accessibility pane). Adding an app there shows "Choose Apps for NinjaClipy.app to Control" with two buttons: **Override System Protections** (everything) or **Choose Apps** (scope it to named apps).
- The list shows every such app (Raycast, Rectangle, Karabiner, Claude…) as "Control your entire Mac and all apps". That is macOS's generic wording for this permission. NinjaClipy does **not** read the screen or log keystrokes. The user read it as "narc", and that reaction is the product problem. Nothing has been granted yet; NinjaClipy is only in "Recently Requested".
- **Bug:** the menu item "Grant Accessibility access…" opens the plain Accessibility pane (`x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility`), which is the wrong place on macOS 27. Find the right deep link (or just open Privacy & Security) and fix. Don't trust macOS settings paths from memory; check against this macOS version.

## Ideas to evaluate (none built)
1. **No-permission mode.** `⌥⌘N` stages the last N items on the clipboard as multiple pasteboard items, and the user presses `⌘V` once. No synthetic keystrokes, so no scary permission. Works only in apps that accept several items in one paste (many chat apps take multiple files/images; text can be joined with newlines). Untested: check that the Claude desktop prompt box takes multiple images from a single paste.
2. **"Choose Apps" scoping.** Document that users can grant control of only their chat apps instead of the whole Mac.
3. **Screenshot-file mode.** Plain `⌘⇧3` saves a file and does not touch the clipboard, so today the user must use `⌃⌘⇧3`. Watch the screenshot folder (read from macOS's screenshot location setting) and count new files as clips. The user has not said yes to this.
4. Optional newline separator between pasted text items (not added, since Return would send a chat prompt).

## Decisions made with the user
- Trigger: `⌥⌘1…9`, one chord per count (checked: no macOS, Karabiner or Rectangle binding conflicts; Xcode uses `⌥⌘1…7`, hence step-aside). Binds to physical keys, so Thai layout works.
- Order: oldest first.
- Tiny new Swift app, not a fork of Clipy. No network code at all.
- Plan: dogfood about a week, then decide on open-sourcing. Aim is a free, single-purpose tool in the user's "FreeFromFriction" style (their planned LLC). Permission friction cuts against that ethos, hence the ideas above.

## Research summary
- Nothing found that pastes "last N in one chord, chronological, no queue setup". Closest: Raycast "Paste Sequentially" (one item per press, newest first, resets after a timeout), Pastebot Stacks (paid, per-item), CmdVees / Clipboard Booster / Batch Clipboard / Paste Queue (queue-based), Alfred merge, Maccy issue #239 (open request), StashDeck "Multi Paste" (unverified). Clipy: not checked in depth. Search was not exhaustive.
- Open question: whether Raycast's screenshot grid allows multi-select copy (untested by the user).
- Clipy (the installed clipboard manager) has "Send crash reports and usage logs" ticked by default; the user disliked the opt-out.

## Review history
Sonnet and Codex reviewed 0.1.0. Fixed: clipboard restore could destroy a freshly copied password; fixed sleeps too short for Electron/large images; no byte caps; App Nap and slow polling; lost type order; clipboard at launch not recorded; unmarked secrets lingered (now expire). 0.1.1 was a small obvious fix and got no review.

## Next steps
0. **Research first (the user asked):** how well-trusted apps that need this same permission (Raycast, Rectangle, Maccy, Karabiner, Moom, Ice, Thaw) ask for it without scaring people. Look at their first-run flow, wording, any explainer shown before the macOS dialog, and their docs/FAQ, **verified on macOS 27.3 and not from memory**. Install flows are the "default happy path": the user approved those apps without a second thought. Goal: NinjaClipy's first run should feel as calm as theirs (a plain explainer before the system dialog, a one-line "why", a direct button to the right pane).
1. Fix the permission deep link; decide on the no-permission staging mode (idea 1).
2. Grant permission, then test the real paste in the Claude desktop prompt box: 3 images, 3 texts, mixed, a slow large image, and confirm the clipboard is restored.
3. Decide on the screenshot-file mode with the user.
