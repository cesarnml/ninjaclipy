# NinjaClipy without permissions

Status: designed with Cesar on 2026-12-27, not built. He hasn't said to start yet.

## Why
NinjaClipy does nothing after installing until macOS's Accessibility permission is granted. macOS doesn't require that: the app keeps itself asleep (`awake` in `Sources/App.swift`). Most of what it does needs no permission, so it should work right after installing, with the permission as an upgrade.

## The two modes
Copying screenshots and the shortcut are the same in both.

| | Option + Command + V |
|---|---|
| No permission | opens NinjaClipy Popup with the bundle, and you drag it into your message |
| With permission | pastes the bundle for you, as today |

Granting the permission only takes away the drag.

## Decided by Cesar
1. **Dragging is the one supported way without the permission.** It works the same in Claude, Codex and Antigravity.
2. **No Command + V path, and no hint about one.** It would work in Claude and Codex but not in Antigravity, and he wants a single way of doing it, not one that splits by app.
3. **The shortcut stays Option + Command + V.** Without the permission it shows the bundle, ready to drag.
4. **Allowed in some apps only (macOS 27.3 and later):** in an app that isn't allowed, show the popup to drag from, not an error.
5. **Pressing it again after a drag** shows the same shots again, with a line saying you already pasted them. No second press needed: you still have to drag, and Esc or the ✕ closes it. The likely reason is that they went into the wrong agent.
6. **No setup.** With no permission to ask for, there's nothing to set up.

### Turned down
- **Option + Command + V, then Command + V.** An "assembly line" of shortcuts for one action. This was the old two-step paste, removed in 0.9.1.
- **Command + V once per screenshot in Antigravity.** It attaches only the first file of a paste, so pressing it three times would add the same screenshot three times unless the clipboard changed in between.

## Confirmed
- Antigravity accepts several screenshots dropped at once (Cesar tried it, 2026-12-27).
- The popup already drags the whole bundle, as half-size copies (`DragShots` in `Popup.swift`, `Lean.start`), and a finished drag already counts as a paste (`bundleDragged`).

## Follows from that (Claude's proposals; Cesar hasn't objected)
- **Leave the clipboard alone.** Command + V keeps pasting whatever was copied last, as the README promises.
- **The popup stays open** until the bundle is dragged or the popup is closed. Today it hides after a few seconds, unless the pointer is on it or its keys are held.
- **One welcome screen replaces setup:** copy screenshots, press Option + Command + V, drag them in, plus Open at login. NinjaClipy lives in the menu bar, so without it a first launch would look like nothing happened.
- **The permission is offered in Settings,** with one quiet line on the welcome screen, and never by interrupting later. The guide beside System Settings (`Guide.swift`) stays, for people who choose it.

## What the permission is still for
1. Pressing Command + V, or choosing Paste from the menu when only some apps are allowed (`postCmdV`, `pressPasteMenu`).
2. Skipping screenshots that are already in the message (`Prompt.attached`). Without it there's no duplicate check.
3. Finding the text box, to put a popup beside it (`TypingSpot.box`). Without it the popup uses the pointer or the middle of the window. That only matters when popups are set to appear nearby.
4. Selecting Screenshots in System Settings (`MacKeys.chooseScreenshots`). Without it the page opens and you select it yourself.

Watching the clipboard, the shelf, NinjaClipy Zoom, drawing, the shortcuts and the Option + Command peek don't use it.

## What changes in the code
- `awake` does two jobs now: "the app is on" and "it can paste". Split them. The first is always true, and only pasting checks the second.
- `pasteBatch`: without the permission, show the bundle in the popup and stop there. Don't touch the clipboard.
- `Popup`: a way to stay open until dragged or closed.
- The same choice for the menu's Paste item and the `ninjaclipy://paste` link.
- `showNotHere` ("doesn't have permission to paste in …") gives way to the popup.
- Words: the welcome window, the menu's Finish Setup, the dimmed icon, the "lost its permission" popup, the README and the site's docs all say or imply that nothing works without it. Read `~/code/voice/voice.md` first.
