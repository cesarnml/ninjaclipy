# NinjaClipy without permissions

Status: Cesar said go on 2026-12-27. The mode itself comes first. The welcome screen and its videos follow once he has picked the ninja.

Don't release, or change the README or the site, until the welcome screen is in: both describe the released version, and the site goes live on every push.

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
7. **A welcome screen with two pills,** in place of setup. See below.
8. **The permission is still asked for all apps** (Override System Protections, the five locks), since that's what the guide is built for. Allowing NinjaClipy app by app is how Apple wants it done and is the right thing in the end, but it costs the user two Touch IDs per app. TBD, not now.

### Turned down
- **Option + Command + V, then Command + V.** An "assembly line" of shortcuts for one action. This was the old two-step paste, removed in 0.9.1.
- **Command + V once per screenshot in Antigravity.** It attaches only the first file of a paste, so pressing it three times would add the same screenshot three times unless the clipboard changed in between.

## Confirmed
- Antigravity accepts several screenshots dropped at once (Cesar tried it, 2026-12-27).
- The popup already drags the whole bundle, as half-size copies (`DragShots` in `Popup.swift`, `Lean.start`), and a finished drag already counts as a paste (`bundleDragged`).

## Follows from that (Claude's proposals; Cesar hasn't objected)
- **Leave the clipboard alone.** Command + V keeps pasting whatever was copied last, as the README promises.
- **The popup stays open** until the bundle is dragged or the popup is closed. Today it hides after a few seconds, unless the pointer is on it or its keys are held.
- **The permission is offered on the welcome screen and in Settings,** and never by interrupting later. The guide beside System Settings (`Guide.swift`) stays, for people who choose Paste.

## The welcome screen
NinjaClipy holds out two pills. It's a nod to The Matrix: he wears small round shades, on this screen only. No Matrix characters, footage or quotes.

| | Left, blue | Right, red |
|---|---|---|
| Name | Drag & Drop | Paste |
| Status | a green check, "Ready to use" | "Takes about a minute to set up" |
| What you get | Press Option + Command + V, then drag your screenshots in. | Press Option + Command + V and NinjaClipy pastes your screenshots for you. In Claude, Codex and Antigravity, it skips the ones already in your message. |
| Button | Start Using Drag & Drop | Set Up Paste |

- **Left and right are as you look at the screen.** Red is on the right because it's the right thing to do (Cesar).
- **Blue is where you already are,** just by reaching this screen. Red takes effort and is worth it. The design should make that clear without spelling it out: blue looks finished, red glows a little more.
- **Closing the window, or giving up on the permission, leaves you on blue** with a working app.
- **Each side has a short Remotion video** of how it's used: silent, built into the app, playing only while the window is open, and a still picture with Reduce Motion on.
- **The words "red pill" don't appear.** Online they carry other baggage. The picture says it.
- **No jokes past this screen.** Whoever picks red is about to face macOS's warnings, so the guide stays plain.
- The "You did it!" page stays, at the end of the red side.
- No duplicate check on the blue side, and that's fine: dragging is deliberate (Cesar).

## What the permission is still for
1. Pressing Command + V, or choosing Paste from the menu when only some apps are allowed (`postCmdV`, `pressPasteMenu`).
2. Skipping screenshots that are already in the message (`Prompt.attached`). Without it there's no duplicate check.
3. Finding the text box, to put a popup beside it (`TypingSpot.box`). Without it the popup uses the pointer or the middle of the window. That only matters when popups are set to appear nearby.
4. Selecting Screenshots in System Settings (`MacKeys.chooseScreenshots`). Without it the page opens and you select it yourself.

Watching the clipboard, the shelf, NinjaClipy Zoom, drawing, the shortcuts and the Option + Command peek don't use it.

## Built so far (2026-12-27, not released)
- The app is always on. `canPaste` in `App.swift` replaces `awake` and only decides whether it pastes.
- `showToDrag`: the paste shortcut, the menu ("Show 3 Shots to Drag") and the launchers' paste command open the popup wherever pasting isn't allowed. The clipboard isn't touched. A new copy joins the popup, a drag empties the bundle, and opening the shelf closes the popup.
- `Popup.staying`: up until it's dragged from or closed.
- Settings are always there, with Set Up Paste in the shortcuts card.
- The first-launch window is a stand-in, in the words above.

## Still to do
- The welcome screen with the pills, and its two videos.
- The README, the site and its docs, together with the release.
