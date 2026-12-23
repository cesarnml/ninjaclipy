# NinjaClipy handoff (2026-12-23, 0.7.0)

Pick up from here in a fresh session. Read this, then `README.md` and `Sources/`.

## What changed in 0.7.0
- **Shelf window** (`ShelfWindow.swift`): every shot from the last 24 hours, newest first. Clicking picks what the next `⌥⌘V` pastes, saved as you click. Filters: not used yet, taken in, pasted into. Space or a popup's picture enlarges; delete one, the picked ones or all (replaces Clear Shelf). Opens with `⌃⌥⌘V` (editable, removable) or from the menu.
- **The bundle is a saved list** (`Shelf.bundle`, `pasted`), no longer "every shot not pasted yet". A copy after a paste starts a new one; a copy into an unpasted one joins it. A 0.6 `shelf.json` is read into it.
- **Popups:** the ninja (`assets/NinjaPeek`, cropped from `site/ninja.webp`) looks over the card's top edge. One popup glides to the next in 0.15 s. Clicking him does nothing yet; opening the shelf was suggested.
- **Appearance** setting: same as the Mac, light or dark (`Prefs.look`).
- The permission card answers macOS's warning: no recording of screen, sound or typing, now or ever.

## What changed in 0.6.0
- **No screenshot keys of our own.** `⌥⌘3`/`⌥⌘4` and the Screen Recording permission are gone: they duplicated macOS's. NinjaClipy keeps whatever image is copied, by any shortcut. Settings and Welcome show the Mac's own copy shortcuts, read only.
- **Antigravity** (2.43.0) attaches only the first file of a paste (its handler does `items.find(file)`), so apps in `oneAtATime` get one paste per shot, 0.45 s apart. If it's interrupted, the shots that didn't go in are ready again.
- **Popups** (`Popup`) replace the toasts: above the text box in use (Accessibility; Electron apps answer only while `AXManualAccessibility` is on, so it's switched on for the question and off again), else by the pointer, else mid-window. A setting puts them bottom right. `sharingType = .none` keeps them out of screenshots, so they can't be screenshotted for a bug report either. The ✕ closes; it no longer deletes. Pictures can be dragged out, the whole bundle at once.
- The bundle shows on every switch to an agent until it's pasted (0.5 showed it once).
- **The paste shortcut and the peek keys can be changed.** The paste shortcut needs two modifiers.
- Shots record the app they came from (`app`) and where they were pasted (`usedIn`), for the shelf's filters.
- The DMG window matches the landing page: `assets/dmg/make-background.sh` draws it from the site's own art, `settings.py` lays it out (`dmgbuild`).

## Decided with the user (2026-12-23)
- One active bundle. After a paste it can be pasted again anywhere; the next copy starts a new one.
- Works in every app; designed and tested for agents and Finder.
- Later, small: an About item.

## What changed in 0.5.0
- **`⌥⌘V` pastes in one press.** The batch goes through the clipboard as file URLs, NinjaClipy presses `⌘V`, and 2 s later the previous clipboard goes back (skipped if something else was copied meanwhile, or if it was over 100 MB). `⌘V` is never changed. Without permission the batch stays on the clipboard and a toast says to press `⌘V`.
- **No accidental doubles.** Same app, nothing new: the first press asks, a second within 5 s pastes. Another app pastes straight away.
- **Preview.** On switching to an AI app (`agentApps`), once per batch; and on holding `⌥⌘` for about half a second (read in the clipboard poll, no permission needed). The menu bar shows the count.
- **Finder** pastes copies into the open folder. `⌥⌘V` is given back to Finder while files were the last thing copied (its Move Item Here). An old Step Aside entry for Finder is removed once (`migratePrefs`).
- **Permission guide** (`Guide`): opens the exact page, outlines the settings area, and a card says what to click. It follows the System Settings window by its frame, hides when another app is in front, and closes itself when allowed or after 10 minutes.
- **macOS 27.3** renamed the page to System & App Protection Override and replaced its switches with a list and a + menu. It also lets people allow single apps; `PastePermission` checks both, and with a single-app grant the paste goes through the app's own Paste menu item instead of a key press.
- Short menu; everything set once is in a Settings window, which also reports the Mac's own screenshot keys (read only).
- The welcome window asks for one thing. The screenshot-key permission waits until `⌥⌘3`/`⌥⌘4` is first used.
- Shots are named like macOS names them.

## Not yet verified in 0.5.0
The Mac was locked while this was built, so these have not been checked:
- One-press paste into Codex and ChatGPT, and the clipboard going back. (Cesar confirmed one-press paste in Claude and Finder on 2026-12-23.)
- The toasts and preview on screen, and the guide over System Settings, including the last step on 27.3 (the wording comes from macOS's own text; the click-through wasn't seen).
- Pasting with a single-app grant on 27.3.

## The app before 0.5.0
Where this differs from the section above, the section above is right.

## What it is now
A screenshot shelf, not a general clipboard manager (the 0.1.x "paste the last N clipboard items" idea was dropped).
The user takes single-use screenshots with the *copy* variant and wants them in an agent's prompt box quickly, several at once, oldest first, without files piling up anywhere they have to manage.

- Every copied image (no text, file URLs or concealed types alongside it) is saved as a PNG on the shelf: `~/Library/Application Support/NinjaClipy/Shelf` plus `shelf.json`. Deleted after 24 hours; caps of 200 shots, 300 MB, 25 MB per shot.
- Shots since the last paste form the batch. `⌥⌘V` writes the batch to the clipboard as file URLs, oldest first; the user presses `⌘V`. With no new shots, `⌥⌘V` re-stages the last batch.
- Toast (bottom right, non-activating panel): thumbnail, "N shots in batch", ✕ to drop the shot.
- Own keys `⌥⌘3` (screen) and `⌥⌘4` (selection) run `/usr/sbin/screencapture -c [-i]`.
- Opt-in "Press ⌘V for Me" posts `⌘V` after staging (needs Accessibility).
- Welcome window (0.3.0): opens on first launch and from the menu (Set Up…). One button each for one-step paste (Accessibility) and the screenshot keys (Screen & System Audio Recording); it re-checks every second while open and shows ✓. Screen capture needs a restart to apply, so it offers Restart NinjaClipy. The user asked for this up-front offer instead of asking on first use. `--render-welcome <path>` draws it to a PNG for checking the layout.
- Kept from 0.1: step-aside per app (Xcode default), launch at login, App Nap off, 0.15 s pasteboard poll.

## Decisions made with the user
- Don't watch or manage the Screenshots folder (it can be the Desktop, a folder, or moved later; too hairy).
- Shots are single-use but kept on a shelf for a while, for pasting the same batch into a second agent.
- Permissions are fine if asked calmly: only on first use of the feature, with a one-line why. Their "narc" reaction in 0.1 came from a cold ask that pointed at the wrong settings pane.
- Targets: Claude desktop and Codex (both take a multi-file paste, tested by the user with a Finder copy). Antigravity attaches inconsistently; not a priority.
- Version 2 candidates: a Raycast-like grid of the shelf (dim used shots), a one-by-one paste fallback for apps that can't take several files, opt-in auto-trash, a first-run tip about swapping macOS screenshot shortcuts.
- Menu-bar icon (0.3.1): hooded head with knot tails and slanted eyes, no headband stripe (in one color it read as a sliced head). The user rejected round eyes as a blank stare; the icon should look ready to act. Source is `assets/MenuBarIcon.svg`, exported at 18 and 36 px.

## Verified
- Self-test: 30 checks pass (shot detection, TIFF→PNG, batch order, re-paste, drop, relaunch, expiry, caps).
- Installed and running: a copied test image showed the toast with thumbnail and ✕; `⌥⌘V` (sent through System Events) put three file URLs on the clipboard, oldest first, and marked them pasted.
- `screencapture -c` run by an app without Screen Recording permission exits 1 and copies nothing (probed 2026-12-21 on macOS 27.3), so the first-use ask is required.

## Review (Sonnet + Codex, 2026-12-21)
Fixed: the toast was captured in the next `⌥⌘3` shot; a re-copied image after a paste or after a text copy was silently dropped; the Screen Recording explainer repeated uselessly after macOS's one-time prompt (now points to Privacy & Security, link verified on 27.3, and offers to quit for the change to apply); a toast fade could hide the next toast; "Press ⌘V for Me" couldn't be switched off while Accessibility was missing. Poll slowed from 0.15 s to 0.3 s for battery.

## Not yet verified
- A real `⌘V` of the staged batch into Claude and Codex (expected to match the Finder test).
- `⌥⌘3`/`⌥⌘4` end to end after granting Screen Recording (macOS may ask to relaunch the app after the grant).
- "Press ⌘V for Me" with Accessibility granted.

## Known trade-offs
- `⌥⌘V` is taken globally, so Finder's "Move item here" (`⌥⌘V`) is unavailable while NinjaClipy runs. Step Aside in Finder restores it.
- Expiry runs only while NinjaClipy is running (at launch and every 5 minutes), so a shot can outlive 24 hours if the app is quit for days.
- Image conversion runs on the main thread; a huge TIFF copy could stall the UI briefly. Screenshot copies are PNG, so this was left alone.
- Any copied image counts (a browser "Copy Image" too); a copy carrying text alongside is ignored.
- Public repo since 2026-12-22: https://github.com/cesarnml/ninjaclipy. MIT licensed.

## Releases and updates (0.4.0)
- `./release.sh [--beta] "What changed"` also makes the DMG and updates the Homebrew cask (`cesarnml/homebrew-ninjaclipy`, template in `assets/ninjaclipy.rb`). It builds, notarizes (keychain profile `speakit`), staples and publishes a GitHub release holding the zip and `appcast.xml`. The feed URL is `releases/latest/download/appcast.xml`, so every release must carry an appcast; the script publishes from a draft so it's never missing.
- Updates are signed with the Sparkle key stored in the login keychain under account `ninjaclipy`. If that key is lost, installed copies can't be updated. Back it up: `build/Sparkle-2.11.0/bin/generate_keys --account ninjaclipy -x <file>`.
- A daily check that finds an update shows a toast and an "Install NinjaClipy X…" menu item, never a window over the user's work. The user turns the check off with Check Daily.
- Renaming the app: keep the bundle id `com.cesar.NinjaClipy` and the Sparkle key, and installed copies update straight across. GitHub redirects the feed URL after a repo rename as long as the old name isn't reused.
