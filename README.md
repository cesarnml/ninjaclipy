<p align="center"><a href="https://ninjaclipy.vercel.app"><img src="https://ninjaclipy.vercel.app/readme/hero.webp" width="720" alt="NinjaClipy: copy a few screenshots, paste them all at once. The ninja throws three screenshots into a prompt."></a></p>

<p align="center">
  <a href="https://github.com/cesarnml/ninjaclipy/releases/latest/download/NinjaClipy.dmg"><b>Download for Mac</b></a>
  &nbsp;·&nbsp; <a href="https://ninjaclipy.vercel.app">Website</a>
  &nbsp;·&nbsp; <a href="https://ninjaclipy.vercel.app/docs">Docs</a>
  &nbsp;·&nbsp; Free, macOS 13 or later
</p>

You're showing your agent a bug that takes four screenshots to explain. Copy one, paste it, go back, copy the next, paste it. Again, and again...

NinjaClipy lets you copy all four first. Then press **Option + Command + V** and they all land in your message. Made for the Claude, ChatGPT and Antigravity apps.

## NinjaClipy saves you tokens

The bigger your screenshots, the more tokens your agent charges you. NinjaClipy shrinks them to half size, and your agent can still read everything.

<p align="center"><a href="https://ninjaclipy.vercel.app"><img src="https://ninjaclipy.vercel.app/readme/tokens.webp" width="640" alt="The ninja slashes a screenshot's price from 3,528 tokens to 1,176. A sticker says: 67% off, you saved 2,352 tokens."></a></p>

## Edit the whole batch before you paste

Hold **Option + Command** to see what you're about to paste, then click it to open NinjaClipy Zoom. Press **X** to exclude a screenshot you don't need. Press **P** to draw on one, like a circle around the button that's three pixels off.

<p align="center"><a href="https://ninjaclipy.vercel.app/docs#zoom"><img src="https://ninjaclipy.vercel.app/readme/zoom.webp" width="640" alt="NinjaClipy Zoom flips through five screenshots, leaves one out, and circles a crooked button on the last one."></a></p>

## Install

[Download NinjaClipy](https://github.com/cesarnml/ninjaclipy/releases/latest/download/NinjaClipy.dmg), open it, and drag the ninja to Applications. Or with Homebrew:

```bash
brew tap cesarnml/ninjaclipy
brew trust cesarnml/ninjaclipy
brew install --cask ninjaclipy
```

You can drag your screenshots in right away. Setting up NinjaClipy to paste them for you takes about a minute, and [you can see every step first](https://ninjaclipy.vercel.app/docs#setup).

## NinjaClipy is safe

Dragging needs no permission. To paste for you, NinjaClipy needs one that macOS describes as controlling your whole Mac, and it says so in red. It says that about every app that can press a key for you. NinjaClipy keeps your data private. Always.

Ask your agent to check:

```
Read the source code of NinjaClipy, a Mac app: https://github.com/cesarnml/ninjaclipy
It asks for macOS's Accessibility permission. In plain words: what does it do with that, what does it save, what does it send anywhere, and is there anything I should worry about?
```

## Questions

<details>
<summary><b>Which screenshots does it pick up?</b></summary>

The ones you copy. On a Mac with standard settings that's **Control + Shift + Command + 3** for the whole screen and **Control + Shift + Command + 4** for a selection. Screenshots saved as files aren't supported.

</details>

<details>
<summary><b>Will it paste the same screenshot twice?</b></summary>

Not in the Claude, ChatGPT and Antigravity apps, Claude Code included. It checks which screenshots are already in your message and adds only what's missing.

</details>

<details>
<summary><b>What if I pasted into the wrong place?</b></summary>

Click into the right one and press the shortcut twice. The first press tells you that you already pasted them, and the second pastes them again.

</details>

<details>
<summary><b>Does it change my normal copy and paste?</b></summary>

No. **Command + V** pastes what you last copied, same as always.

</details>

<details>
<summary><b>Where do my screenshots go?</b></summary>

Into NinjaClipy's own folder on your Mac, and they delete themselves after 24 hours. They leave only when you paste them or drag them out.

</details>

Everything else is in [the docs](https://ninjaclipy.vercel.app/docs). If something feels off, [tell me](https://github.com/cesarnml/ninjaclipy/issues).

## For developers

<details>
<summary>Build, test and release</summary>

```bash
./build.sh install     # builds, signs, copies to /Applications
```

Plain Swift, in `Sources/`. The first build downloads [Sparkle](https://sparkle-project.org) (updates) into `build/`. Builds are signed with your Developer ID, if you have one, so permissions survive rebuilds.

- Self-test: `build/NinjaClipy.app/Contents/MacOS/NinjaClipy --selftest`
- Draw the windows to PNGs: `--render-ui <folder> [--dark]`
- Record the pictures above again, after changing them on the website: `uv run --with playwright python record.py`
- Try it with a separate shelf: `open -n --env NINJACLIPY_SHELF=/some/folder build/NinjaClipy.app`
- Release (maintainer): bump both versions in `Info.plist`, commit, push, then `./release.sh [--beta] "What changed"`. `./release.sh --promote` turns a beta into the latest release.

</details>

[MIT license](LICENSE). Made by [Cesar](https://codewithcesar.blog).
