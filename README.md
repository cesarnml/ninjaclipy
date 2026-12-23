<p align="center"><a href="https://ninjaclipy.vercel.app"><img src="site/og.jpg" width="720" alt="NinjaClipy: take a few screenshots, paste them all at once"></a></p>

<p align="center">
  <a href="https://github.com/cesarnml/ninjaclipy/releases/latest/download/NinjaClipy.dmg"><b>Download for Mac</b></a>
  &nbsp;·&nbsp; <a href="https://ninjaclipy.vercel.app">Website</a>
  &nbsp;·&nbsp; Free, macOS 13 or later
</p>

You're showing Claude or ChatGPT a bug that takes four screenshots to explain. Copy one, paste it, go back, copy the next, paste it. Again, and again...

NinjaClipy lets you copy all four first. Then press **Option + Command + V** and they land in the chat together, oldest first.

## How it works

1. **Copy screenshots as you go.** Each one pops up as you copy it, and the menu bar keeps count.
2. **Press Option + Command + V** in Claude, ChatGPT, Codex, Antigravity, or wherever you're typing. They all go in.
3. **That's it.** There's nothing to clean up. Shots delete themselves after 24 hours.

Not sure what you're about to paste? Hold **Option + Command** for a moment and NinjaClipy shows you. Point at it and flip through with the arrow keys, click a check mark to leave a shot out, or click the picture to see it large. You can drag them from there too.

Press again after adding a few more, and only the ones that aren't in your message yet go in.

The shortcuts can be changed in Settings. There's a guide to everything on [the website](https://ninjaclipy.vercel.app/docs).

Want to keep them? Open a folder in Finder and press the same keys.

## Install

[Download NinjaClipy](https://github.com/cesarnml/ninjaclipy/releases/latest/download/NinjaClipy.dmg), open it, and drag the ninja to Applications.

Or with Homebrew:

```bash
brew install --cask cesarnml/ninjaclipy/ninjaclipy
```

It's early days. If something feels off, [tell me](https://github.com/cesarnml/ninjaclipy/issues).

## Questions

**Why does macOS warn me about it?**
To paste for you, NinjaClipy needs a permission macOS describes as controlling your Mac. Window managers and clipboard apps ask for the same one. NinjaClipy uses it to press Paste right after you press the shortcut, to find the text box you're in and which screenshots are already attached there, and to take you to the Screenshots page in System Settings when you click Change. It opens the right page and shows you where to click, and you can take the permission back any time.

macOS's warning lists what an app with this permission could do. NinjaClipy doesn't record your screen, your sound or what you type, and never will. Your screenshots stay on your Mac until you paste them somewhere.

**Can I use it without that?**
Yes. Option + Command + V gets the batch ready, then you press Command + V yourself.

**Which screenshots does it pick up?**
The ones you copy. On a Mac with standard settings that's Control + Shift + Command + 4 for a selection and Control + Shift + Command + 3 for the whole screen; Settings shows yours. Screenshots saved as files are left alone.

**Will it paste the same screenshot twice?**
Not in Claude, Claude Code, ChatGPT, Codex or Antigravity on your desktop. When you press the shortcut, NinjaClipy reads the names of the pictures already attached to your message and adds only what's missing. If you pasted your latest one with Command + V, it leaves that one out too, and pressing again adds it anyway. The names are never saved or sent. Other apps don't say what's attached, so there it stops a repeat once and pastes if you press again.

**Can I choose which shots to paste?**
Yes. Press Control + Option + Command + S, or choose Show Shelf from the menu bar icon, to see everything you copied in the last 24 hours. Click the ones you want, or draw a rectangle around them, then press Option + Command + V in your chat. Point at one and press Space to see it large. You can also drag them out, or delete them.

**Can I circle something?**
Yes. Open a shot large, press P and draw on it. There's nothing to save, Command + Z takes back a line, and the untouched picture stays underneath. If you'd already sent that shot, the drawn one goes in with your next paste.

**Can I change the popups?**
Yes. Settings has their size and where they show up: bottom center, bottom right or near your cursor. You can also turn them off, and then you only see one when you ask for it or a paste needs you.

**Does it work with Raycast?**
Yes. Settings has four commands to add: paste, open the shelf, open Settings and clear the shelf. Other launchers can open `ninjaclipy://shelf`, `ninjaclipy://settings` and `ninjaclipy://clear`. Clearing always asks first. `ninjaclipy://paste` works only from Raycast, Alfred and LaunchBar, so a web page can't paste for you.

**Does it work with Antigravity?**
Yes. Antigravity keeps only the first picture of a paste, so NinjaClipy pastes them one after another. You still press the keys once.

**Does it change my normal copy and paste?**
No. Command + V pastes what you last copied, same as always.

**Where do my screenshots go?**
Into NinjaClipy's own folder on your Mac, until they expire. They leave only when you paste them somewhere. The app goes online once a day to look for an update, and you can turn that off.

**How do I remove it?**
Quit it from the menu bar and drag it to the Trash.

## For developers

<details>
<summary>Build, test and release</summary>

```bash
./build.sh install     # builds, signs, copies to ~/Applications
```

Plain Swift, in `Sources/`. The first build downloads [Sparkle](https://sparkle-project.org) (updates) into `build/`. Builds are signed with your Developer ID, if you have one, so permissions survive rebuilds.

- Self-test: `build/NinjaClipy.app/Contents/MacOS/NinjaClipy --selftest`
- Draw the windows to PNGs: `--render-ui <folder> [--dark]`
- Try it with a separate shelf: `open -n --env NINJACLIPY_SHELF=/some/folder build/NinjaClipy.app`
- Release (maintainer): bump both versions in `Info.plist`, commit, push, then `./release.sh [--beta] "What changed"`. `./release.sh --promote` turns a beta into the latest release.

</details>

[MIT license](LICENSE). Made by [Cesar](https://codewithcesar.blog).
