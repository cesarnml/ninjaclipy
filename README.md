<p align="center"><a href="https://ninjaclipy.vercel.app"><img src="site/og.jpg" width="720" alt="NinjaClipy: copy a few screenshots, paste them all at once"></a></p>

<p align="center">
  <a href="https://github.com/cesarnml/ninjaclipy/releases/latest/download/NinjaClipy.dmg"><b>Download for Mac</b></a>
  &nbsp;·&nbsp; <a href="https://ninjaclipy.vercel.app">Website</a>
  &nbsp;·&nbsp; Free, macOS 13 or later
</p>

You're showing your agent a bug that takes four screenshots to explain. Copy one, paste it, go back, copy the next, paste it. Again, and again...

NinjaClipy lets you copy all four first. Then press **Option + Command + V** and they all land in your message, oldest first. Made for the Claude, Codex and Antigravity apps.

## How it works

1. **Copy screenshots as you go.** Each one pops up as you copy it, and the menu bar keeps count.
2. **Press Option + Command + V** in Claude, Codex, Antigravity, or wherever you're typing. They all go in.
3. **That's it.** There's nothing to clean up. Shots delete themselves after 24 hours.

Not sure what you're about to paste? Hold **Option + Command** for a moment and NinjaClipy shows you. Point at it and flip through with the arrow keys, click a check mark to leave a shot out, or click the picture to open it in NinjaClipy Zoom. You can drag them from there too.

Press again after adding a few more, and only the ones that aren't in your message yet go in.

The shortcuts can be changed in Settings. There's a guide to everything on [the website](https://ninjaclipy.vercel.app/docs).

Want to keep the shots? Press the same shortcut in a Finder folder.

## Install

[Download NinjaClipy](https://github.com/cesarnml/ninjaclipy/releases/latest/download/NinjaClipy.dmg), open it, and drag the ninja to Applications.

Or with Homebrew:

```bash
brew install --cask cesarnml/ninjaclipy/ninjaclipy
```

It's early days. If something feels off, [tell me](https://github.com/cesarnml/ninjaclipy/issues).

## Questions

**Why does macOS warn me about it?**
To paste for you, NinjaClipy needs a permission macOS describes as controlling your whole Mac, and it says so in red. It says that about every app that can press a key for you. NinjaClipy keeps your data private. Always: it never sends your screenshots anywhere. Pasting hands them to the app you chose, and that's all.

Setup takes about a minute, and [you can see every step first](https://ninjaclipy.vercel.app/docs#start). Until you allow it, no screenshots are kept and the shortcuts are off.

**Is it safe?**
Yes. Ask your agent to check:

```
Read the source code of NinjaClipy, a Mac app: https://github.com/cesarnml/ninjaclipy
It asks for macOS's Accessibility permission. In plain words: what does it do with that, what does it save, what does it send anywhere, and is there anything I should worry about?
```

**Which screenshots does it pick up?**
The ones you copy. On a Mac with standard settings that's Control + Shift + Command + 3 for the whole screen and Control + Shift + Command + 4 for a selection; Settings shows yours. Screenshots saved as files aren't supported: macOS shows its preview for a few seconds before there's a file. Copying is instant.

**Will it paste the same screenshot twice?**
Not in the Claude, ChatGPT and Antigravity apps, Claude Code and Codex included. When you press the shortcut, NinjaClipy reads the names of the pictures already attached to your message and adds only what's missing. If you pasted your latest one with Command + V, it leaves that one out too, and pressing again adds it anyway. The names are never saved or sent.

**What if I pasted into the wrong place?**
Click into the right one and press the shortcut twice. A paste clears your bundle, so the same screenshots don't end up in your next message by accident. On the first press NinjaClipy tells you that you already pasted them, and on the second it pastes them again. That works until you copy another screenshot. After that, pick them on the shelf.

**Can I choose which shots to paste?**
Yes. Press Control + Option + Command + S, or choose Show Shelf from the menu bar icon, to see everything you copied in the last 24 hours. Click the ones you want, or draw a rectangle around them, then press Option + Command + V in your chat. Point at one and press Space to open it in NinjaClipy Zoom. You can also drag them out. Press D to delete the one you're pointing at, and Command + Z if you didn't mean it.

**How do I start over with an empty bundle?**
Run Clear NinjaClipy Bundle in Raycast, or press Shift + Command + A on the shelf. The shots stay on your shelf.

**Does it use a lot of tokens?**
It keeps them down, most of all for selections. Agents charge for a picture by its width and height, and a Retina screenshot has twice as many pixels each way as what you see. So NinjaClipy pastes at half size in the Claude, ChatGPT and Antigravity apps, and the text stays readable. In Claude, a selection can cost a third of the tokens or less. The bigger the shot, the less it saves there, because Claude shrinks big pictures anyway. Small ones go in as they are. Your shelf keeps the full size, and Settings can turn this off.

**Can I circle something?**
Yes. Open a shot in NinjaClipy Zoom, press P and draw on it. There's nothing to save, Command + Z takes back a line, and the untouched picture stays underneath. If you'd already sent that shot, the drawn one goes in with your next paste.

**Can I change the popups?**
Yes. Settings has their size and where they show up: bottom right, bottom center or near your cursor. You can also turn them off, and then you only see one when you ask for it or a paste needs you.

**Does it work with Raycast?**
Yes. Settings has six commands to add: paste, open your newest shot in NinjaClipy Zoom, open the shelf, open Settings, clear the bundle and clear the shelf. Other launchers can open `ninjaclipy://zoom`, `ninjaclipy://shelf`, `ninjaclipy://settings` and `ninjaclipy://clear`. Clearing the shelf always asks first. `ninjaclipy://paste` and `ninjaclipy://clear-bundle` work only from Raycast, Alfred and LaunchBar, so a web page can't do either for you.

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
