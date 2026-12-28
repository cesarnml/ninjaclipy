# NinjaClipy handoff (2026-12-28, 1.4.1)

Pick up from here in a fresh session. Read this, then `README.md` and `Sources/`.

**Next up:** nothing agreed. The landing page covers Paste and Drag & Drop since 2026-12-28 (below), and what's still open is at the end of `docs/no-permission-mode.md`. NinjaClipy works without any permission since 1.3.0 (2026-12-27).

## Names
The parts of the app are NinjaClipy Popup, NinjaClipy Zoom (`BigView.swift`, "the large view" in older notes), NinjaClipy Shelf and NinjaClipy Settings. Use the full name in headings and the first time one comes up; after that "the popup" or "the shelf" is fine. Never "Zoom" on its own to users: that's a video call.

**App names:** Claude, ChatGPT and Antigravity, as they're called on the Mac. ChatGPT is never called Codex any more (Cesar, 2026-12-28). Other agent apps probably work with full access, but aren't tested, so we don't promise them.

## What changed in 1.4.0
- **Ask First works.** For an app on Ask First, macOS only puts its question to people when NinjaClipy makes a real request; the quiet check just says no. `askFirst` in `App.swift` makes one request per paste, waits while macOS's box is up, then pastes, or shows the bundle to drag after Not Now. Apps that aren't on the list stay silent, and so does a Mac with no permission at all (measured on 27.3).
- `PastePermission.covers` can't tell Ask First from not on the list. `Prefs.asks` remembers the apps macOS has asked about; `Prefs.choseApps` keeps a day's end from reading as a lost permission.
- **Choose Apps is a route now,** still second to Override System Protections. Its card plays how to add each app and set it to Always (`AppsPicture`), and ticks off each app that's on Always. The guide ends when that dialog closes, not after the first app. Once every app is ticked it says Click Done (1.4.1). Live Activity is drawn switched on, macOS's default (Cesar checked): it tells people if we misbehave, so never suggest turning it off, and don't mention it. Cesar went through the whole route for real on 2026-12-28. Someone who gets lost in it still has Drag & Drop, so don't build more around its edge cases.
- The password box over the Choose Apps list can mean adding, changing or removing, and its size doesn't say which, so the card stays put for all of them.

## Landing page (after 0.9.5)
- **Each section sells one reason to use the app.** No internal details: paste order and "since your last paste" stay in the docs. No setup section: the app teaches setup, and the docs have the steps.
- **Paste or Drag & Drop** (2026-12-28): two tabs on the demo's own window, with the ninja in shades between them. Picking one turns the page red or blue (`data-pill` on `<html>`; `.on-red` and `.on-blue` hold the words that differ) and plays its demo. Cesar's calls: the switch isn't at the very top, because a choice there isn't selling anything. The page opens on Paste, since the app is opinionated, and missing the switch is fine. Keep the area by the download button calm: names only on the tabs, and Download is the only white button. The switch must not push Download down.
- **The scenes** (`.scene` in `site/`) are drawn finished in the HTML. `site.js` puts them back to the first frame, starts one when all of it is on screen (or as much as fits), and adds a class per step; a click replays it.
- **"NinjaClipy saves you tokens"** (`.tokens`): 3,528, 1,176 and 67% are from a real 2300×1534 selection pasted into Claude. Cesar wants it said plainly there, with no footnote about bigger shots; the docs have that.
- **The README's pictures** (`site/readme/`) are the site's scenes recorded by `record.py`; run it again after changing `#demo`, `.tokens` or `.zoom`. The README loads them from the website, since GitHub's own image server failed on the old banner.
- `site/docs/zoom.webp` comes from the app: `--render-ui <folder> --dark` with `NINJACLIPY_SHELF` set to a folder of sample shots, `big.png`.

## What changed in 1.2.2
- **Every paste and drag is half size**, wherever it goes (`Lean.start`, `putOnClipboard`). Going by the app in front got it wrong while NinjaClipy's own window was in front. Cesar: NinjaClipy is for pasting into agents, and anything else is sprinkles. "Paste size" in Settings turns it off; the shelf keeps the originals. This replaces the rule under 1.2.1.

## What changed in 1.2.1
- **Drags from the popup are half size too** when an agent is in front (`Lean.start`). A drag's target isn't known when it starts, so a folder behind Claude gets the small one. Drags from the shelf stay full size: that's where you go to keep one.
- **What half size saves:** Claude's app shrinks pictures to 2000 pixels wide, so the bigger the shot, the less half size saves: nothing at 4112 wide, about 40% on a 14-inch MacBook Pro's whole screen. A 2300×1534 selection went from about 3,500 tokens to 1,176 (width/28 × height/28, each rounded up). Never promise "a quarter".

## What changed in 1.2.0
- **Half-size pastes for agents** (`Lean.swift`). Models charge by a picture's width and height, not its file size: Claude one token per 28×28 dots, OpenAI per 32×32. A Retina shot (144 dpi) goes into the apps in `Prompt.readable` at half size, about a quarter of the pixels. Tested on random text at 9 to 13 points: one letter in 720 misread, an I for an l. Full-screen shots gain little in Claude's app, which shrinks pictures to 2000 pixels wide itself. Small shots, 1x screens, dragging and every other app (Finder too) get the picture as it was copied. The copies are made at the press, in `Shelf/Half`, under the same name (smart paste goes by names) and dated like the original, which is how a stale one is told apart.
- **Deleting one shot can be undone** (`Shelf.drop`, `undrop`): D, ⌫ or the trash icon, then ⌘Z. The files stay until the shelf closes. Delete All can't be undone, so it's the one that asks. Return always says yes.
- **Deselect All is ⇧⌘A.** Not Esc: picking, Esc, then pasting is how the shelf gets used.
- **Copied from** (was "Taken in") counts NinjaClipy itself: `frontApp` says where a copy comes from, `lastOtherApp` where a paste goes. The time sits on the picture now.
- **Raycast:** NinjaClipy Zoom (newest shot) and Clear NinjaClipy Bundle (keeps the shots). Cesar wanted no shortcuts of our own for these. A link can bring NinjaClipy to the front with no window, so `stepBack` returns you to your app.
- **Popups are smaller.** Small is 206×133, measured from the Mac's own screenshot preview.

## What changed in 1.1.0
- **A paste empties the bundle** (`Shelf.bundle`), and what it held moves to `Shelf.used`. With nothing new, `⌥⌘V` in any app says "You already pasted these 3 shots" (`askAgain`); a second press within 7 seconds pastes them. A new copy ends that. Cesar first wanted a setting for it; the second press won because a paste into the wrong place shouldn't mean picking the shots again.
- Shots picked by hand on the shelf go in on the first press, even the ones just pasted, unless they're still attached. So does the menu's "Paste 3 Shots Again", which says what it does.
- If everything is still attached, it says "Already in your prompt" and doesn't ask. After a paste that didn't go in, the next press tries again without asking.
- The popup's "again" badge is gone: popups only show shots that haven't been pasted.
- The bundle without permissions, once planned as 1.1, came out in 1.3.0: see `docs/no-permission-mode.md`.

## What changed in 1.0.0
- **Out since 2026-12-24, not announced yet:** the website, updates and Homebrew all give 1.0.0. Cesar's LinkedIn post comes on or after Christmas. For a test version first: `./release.sh --beta`, then `./release.sh --promote`.
- **The last setup page** has a "Not supported" divider, and under it the save shortcuts, dimmed, in the same words as the copy ones above (`MacKeys.saving`). The setup window is 590 points tall to fit it. Saved screenshots stay unsupported: macOS holds the file back for seconds while its preview shows, and dragging the preview away can mean no file at all.
- The name stays NinjaClipy.

## What changed in 0.9.5
- **Canceling the password box** after Choose Apps and Done leaves NinjaClipy on the list with "No apps". The − card (`remove`) now shows for that, and the + card comes back once it's off. macOS answers "denied" when it's on the list and "unknown" when it isn't (`IOHIDCheckAccess`), but a running app keeps its first answer, so a second copy of NinjaClipy asks and quits (`--refused`, 25 ms). Only asked after the box closes, and every 3 seconds while the − card is up. Cesar tried it for real.
- **Settings appear once setup has been finished** (`Prefs.setupDone`) and stay, even if the permission goes. Until then the menu is Finish Setup and Quit (and an update, if there is one). After that a lost permission says Fix Permission.
- **Permissions get plain facts,** no jokes: the banner in Settings, the three popups, the docs.
- **The welcome window's prompt** has a line of text and a real button, Copy Safety Review Prompt.
- **The empty shelf** no longer says "Click the shots you want to paste".
- Testing with another app that has NinjaClipy's bundle ID takes its place under Recently Requested in System Settings. Delete it, `lsregister -u` it, and `tccutil reset Accessibility com.cesar.NinjaClipy`.
- Next: Cesar uses this for a while, the landing page's words and animation get another pass, then 1.0.

## What changed in 0.9.4
- The empty shelf has the ninja with his pockets turned out (`assets/NinjaPockets`, made the same way as `NinjaThumbs`).

## What changed in 0.9.3
Cesar went through setup again and reworded it panel by panel.
- **Every card's heading is the thing to do,** in the words on the button. No "this one", no riddles. The line at the bottom answers macOS's warning: "NinjaClipy keeps your data private. Always." Replaces "Don't trust us?" and the no-recording line in setup.
- **The password box has its own card.** It's a window of System Settings too, 260 wide (321 tall when removing, about 335 when allowing). Over the five locks it's the last step (`allow`); otherwise macOS is taking NinjaClipy off the list (`takeOff`).
- **Choose Apps, then Done:** with no app picked, macOS itself asks for the password to remove NinjaClipy. After that the + card comes back (`again`); if macOS still has it on the list, the − card (`remove`). Leaving the wrong-door or password card waits a second, so nothing flickers.
- **The five locks play as a loop** (`LocksPicture`), about 3% of one core while showing. Reduce Motion and the website get a numbered still.
- **One last page instead of two:** thumbs up, one burst of confetti, the shortcuts, Open at login. No test screenshot, no Raycast (it's in Settings).
- Popups start small and in the bottom right corner. Anyone who never chose gets that too.
- `assets/NinjaThumbs` was made with Codex's image tool from `Ninja@2x.png`, on green, then cut out.

## What changed in 0.9.1
Cesar installed 0.9.0 as a stranger. The permission step was a trap and the words were too many.
- **Asleep until allowed** (`awake` in `App.swift`): no copies kept, no popups, no shortcuts, a dimmed icon and Finish Setup in the menu. Losing the permission later says so once and leaves the shelf open. The old two-step paste (⌥⌘V, then ⌘V) is gone on purpose.
- **Setup** (`Setup.swift`): a welcome window with one thing to do at a time (OK, take a screenshot, done), and a card beside System Settings with a drawn picture of the button to press. System Settings' dialogs are windows of their own, and any app can read their size: 540×338 asks which door, 540×915 is the five locks, about 460×340 is the wrong door (Choose Apps). `SetupPage.now` turns the page by that alone. If a macOS update changes those sizes, that's where to look.
- **Full access is the way shown.** Choose Apps works too: `PastePermission.ready` is true once one app here is allowed, and elsewhere he says "I'm not allowed in … yet". macOS can report being trusted with no app chosen, so `any` alone means little.
- **Lost copies, found:** a copy empties the clipboard and fills it a moment later without changing the count again. Looking in between lost the shot. `poll` now looks again for up to three seconds.
- **Menu:** what you do, a line, Settings and Quit. **Settings** fits the smallest window (1040×700) without scrolling; that's also the minimum. The window grows, and remembers its frame for each screen size. Tabs never move it.
- Whole screen comes before selection everywhere, whatever keys they have.
- **Site:** the demo is an agent's app with steps of one signup, "one shortcut" (never "three keys"), and folded setup steps drawn by the app itself (`--render-ui`, `NINJACLIPY_STOCK=1` for a new Mac's screenshot keys). Names, in this order: Claude, Codex, Antigravity. Docs say ChatGPT once, since that's the app's name.
- Dev checks: `NINJACLIPY_PERMISSION=<file>` with none, some or all in it stands in for macOS's answer, live.

## What changed in 0.9.0
- **The pen** (`Pen.swift`): P or the pen button in the zoom. Red with a thin white edge, freehand only. Lines are kept with the shot (`Shot.drawing`, in parts of the picture's size) and drawn over the untouched picture on screen. `Shelf.draw` makes the flattened copy ("… drawn.png") once the pen has rested for a moment; `finishDrawings` makes it at once for a paste or on quitting.
- Drawing puts a shot in the next paste. If it had been pasted, the copy gets a new name ("… drawn 2.png"), so smart paste sees a different picture.
- ⌘Z undoes back to how each shot was when the zoom opened, a Clear included, then takes back older lines one at a time.
- Two builds at once can leave an app without its icon (`actool`), so `build.sh` checks. Don't build while `release.sh` is building.

## What changed in 0.8.0
Never released on its own: a slow connection stopped it twice, so it went out as part of 0.9.0.
- **One window, three tabs** (`MainWindow.swift`): Shelf, Settings, About. `Stage` opens it on the desktop and screen you're on, over full-screen apps too, and makes NinjaClipy a regular app (Dock, ⌘Tab, menu bar) only while a window is open. The window is built afresh each time, so nothing in it runs while it's closed.
- **The look** (`Look.swift`): the landing page's red with white keys for tabs, the ninja's navy as the dark ground. The strong red is for the header, the ninja, popup borders and deleting; whatever is picked or on is `Look.coral`, since red read as a warning.
- **Popup:** just the picture, with the ninja, the keys and the ✕ straddling its top edge. A check mark leaves a shot out of the paste (it stays in that popup and on the shelf). Three sizes, three places (bottom center by default), an off switch. It stays while the peek keys are held. Esc and the arrow keys are its own only while the pointer has moved onto it: global hotkeys taken for that moment, so Esc in an agent still stops the agent. Clicking ✕ has the ninja throw a shot at it; closing by itself or by Esc doesn't.
- **Zoom** (`BigView.swift`): one large view for popup and shelf, a panel that takes the keyboard without activating NinjaClipy (`Viewer`). Closing it puts you back where you were. A strip of thumbnails in the bottom bar. From the shelf the arrows go through the picked shots, or everything showing when the one opened isn't picked.
- **Shelf:** a rectangle from the empty space replaces what's picked (⇧ or ⌘ adds), ⇧-click picks a run, ⌘A picks all showing. No arrow keys in the grid: "highlighted" and "picked" would look alike. Default shortcut is `⌃⌥⌘S`; `⌃⌥⌘V` belongs to Vivid.
- **Smart paste** (`Prompt` in `Paste.swift`): at the press, reads the names of attached pictures near the text box through Accessibility and pastes only what's missing. Claude Code, Codex and Antigravity call them "Remove <file>"; Claude's chat puts a number and `_` in front. A picture pasted with ⌘V is always "image.png", so if the newest shot is still on the clipboard it's taken for that one and left out until pressed again. Apps not in `Prompt.readable` keep the old stop-once check.
- **"Change…"** (`MacKeys.openSettings`): System Settings keeps whatever item was selected, so NinjaClipy waits for the list and selects Screenshots itself. Without the permission it quits and reopens System Settings.
- **Shortcut recorder:** a refused shortcut shakes and the old one stays. One line at the bottom of the card always holds the message, so nothing moves. macOS never tells us which app owns a shortcut.
- **No popup on switching to an agent** any more: holding the peek keys replaced it.
- **Links:** `ninjaclipy://shelf`, `settings`, `clear` (asks first, since any web page can open a link), and `paste`, accepted only when the sender is a known launcher (`Launcher`, from the Apple event's sender pid). Raycast opens links through `open`, which has often quit before we look, so a sender that's gone counts while a launcher is running (1.2.3; until then commands from Raycast were dropped at random). `clear-bundle` takes anyone. Settings hands them to Raycast through its quicklink import page, whose address differs between Raycast 1 and 2 (taken from raycast/ray-so). Raycast 2 takes only its own icons, and doesn't say which commands it has: one counts as added once it has been run from there.
- Supported apps, desktop only: Claude Code (first among equals), Claude, ChatGPT/Codex, Antigravity. No terminals.
- Naming: settled on 2026-12-24, it stays NinjaClipy.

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
- One active bundle. A paste empties it; pressing twice pastes the same shots again, anywhere, until the next copy (changed 2026-12-25, 1.1.0).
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
