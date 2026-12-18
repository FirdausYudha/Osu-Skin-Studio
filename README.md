# osu! skin studio

Build your own **osu! stable** skin by mixing parts of the skins you already have, importing your own sounds and images, or generating new ones.

It's a separate window that only reads and writes files in your Skins folder. It never touches the game client.

![osu! skin studio](docs/screenshot.png)

**New to skinning?** Read the **[Module](docs/MODULE.md)**: sizes and step-by-step instructions for making every skin part from scratch (also opens from the **Module** button in the app).

Also check out [osu! beatmap browser](https://github.com/FirdausYudha/Osu-Beatmap-Browser): search and download beatmaps straight into osu!.

## Features

**Mix & match**
- Choose a base skin (with search), start blank from osu!'s default, or use the starter template (generated cursor, hit circles and numbers).
- Over 200 elements in 10 groups, for osu! and **osu!mania**. Sounds cover every osu!stable sound on the osu! wiki: hitsounds, taiko and nightcore, game sounds (fail, combobreak, countdown...) and menu sounds (clicks, hovers, pause menu, multiplayer). Every sound has a play button.
- **Tap the preview** (or press Z / X) to hear your hitsound as if you hit a circle. Hold Ctrl for clap, Shift for finish, Alt for whistle.
- The skin list on the left can be resized (drag the gap next to it) or hidden with the menu button or **Ctrl+B**, to give the elements more room.
- **New skins show up by themselves** when you come back to the window, for example after importing one in osu!. The refresh button next to **Folder** (F5) does it right away and also re-reads the skins you already had. Your unsaved work stays.
- **Delete a skin** with the bin button next to its name in the list. It asks first and moves the folder to the Recycle Bin. Parts you already took from it stay in your new skin.
- **Select several elements:** Ctrl+click adds or removes one, Shift+click adds a range. None, Use, Import, Reset and the Designer recolor then change all of them at once (Use takes each one the skin has). Works across groups and in search results.
- The preview and selected-element panel on the right can be resized too: drag the gap to its left.
- The selected-element panel has its own search: type part of a skin's name to list only those skins. It stays while you click other elements, so you can quickly take several parts from one skin.
- **Search elements** (above the groups, or **Ctrl+F**) finds any element by name in every group, e.g. `cursor`, `hit300`, `clap`.
- Select an element to see every installed skin that has it, with sound previews and thumbnails. Click **Use** to take it, or **All** to take the whole group from that skin.
- **Import** to use your own `.wav` / `.ogg` / `.mp3` or `.png`.
- **None** is a choice for every element: it hides it in game (blank image or silent sound), e.g. no cursor trail, no 300s, no hit lighting, muted clap.
- Includes the HP bar parts and the key overlay on the right side of the screen (`inputoverlay-key`, `inputoverlay-background`; its text colour is in skin.ini).
- **Missing parts** lists elements the skin lacks and images without an `@2x` version. Click one to fix it.
- **Live preview** that follows what you're editing:
  - Circles: two hit circles in your combo colour with their numbers, an animated approach circle, the guide line between them (osu! calls it `followpoint`), and cursor. Select a slider part to see the slider instead (body in your slider colours, head, ball, follow circle, tick, reverse arrow) with the cursor on the ball.
  - Cursor: the cursor and trail on their own, bigger.
  - Interface: HP bar and key overlay as laid out in game, or the selected interface image.
  - Judgements: 300 / 100 / 50 / miss. Numbers: numbered circles plus score, combo and accuracy.
  - **Play mode**: move the mouse over the preview and it becomes a tiny osu! with your skin. Your cursor and trail replace the mouse, circles appear with approach circles, and you hit them with left / right click or Z / X. You get 300 / 100 / 50 / miss from your timing (overall difficulty 5). Set the speed with **Play pace** under the preview: osu!'s approach rate from 1 (slow) to 10 (fast), 5 by default, with your hitsound, judgement images, combo, accuracy and combobreak. Select a slider part and you play sliders instead: hit the head, hold and follow the ball. Judgements drawn as animation frames (`hit100-0.png`, ...) are used like osu! does. Move the mouse out and it's back to the still preview.
  - Play mode only runs while the mouse is over the preview (at most 60 frames a second), and stops when you switch to osu!, so it costs nothing while you play.
  - Mouse wheel or **+ / −** to zoom, right-drag to move (outside play mode), drag the bar under it to make it taller.
  - The approach circle animation pauses when the window is in the background.
  - Mania: your stage with notes, hold notes and keys for the key count you pick. Play mode drops notes: press osu!'s default keys (4K `D F J K`, 7K `S D F Space J K L`) or click the columns.
- Stop a playing sound with the **stop** button, **Esc**, or by clicking its ▶ again.

**osu!mania** ([step-by-step module](docs/MODULE-MANIA.md))
- Elements > **Mania** has every mania part: notes, hold notes, keys, stage, lights, judgements and combo burst, plus the hitsounds mania plays.
- **All** next to a skin takes its complete mania look: every image, also the ones its `skin.ini` keeps in subfolders, and its settings for each key count. **Undo** brings yours back.
- **Stage settings** for 1K to 18K: column width, hit position, judgement and combo position, colours, and more. The preview follows while you type.
- Parts you change work in every key count, even in skins whose `[Mania]` sections point to other files.
- Not in the preview: notes going up, bar lines, and repeated hold note bodies. They work in osu!.

**Updates**
- Skin studio updates itself from this repository when it starts: it compares its files with the newest version on GitHub and downloads only what changed, in the background. A pink **Restart to update** button shows when it's ready.
- **Update** (top right) checks right away, and has the switch to turn automatic updates off. When off, skin studio only contacts GitHub when you click it.
- Every file is checked before anything is replaced, and the old version is kept in `backups`. If something fails, the old version stays. Your skins, settings and AI key are never touched. Changes you made to the program's own files are replaced (find them in `backups`).
- In a Git clone it never overwrites files, it only tells you there is something new: use `git pull`.
- `osu-skin-studio.exe` only starts the script, so it isn't updated.
**AI theme** (optional)
- Describe a look ("deep ocean at night, neon cyan"). The AI picks combo, cursor, hit circle, number and slider colours, plus hitsounds from one of your skins, then everything is generated.
- **Local**: any model in [LM Studio](https://lmstudio.ai) or Ollama. Start LM Studio's server (Developer tab), click **Load list**, pick a model. Free, and nothing leaves your PC.
- **Claude API**: paste an API key from platform.claude.com (or set `ANTHROPIC_API_KEY`). Each theme is one small paid request. Your theme text and skin names are sent to Anthropic.
- Settings are saved in `ai.xml` next to the script. The key is encrypted for your Windows account only, and the file is never committed.

**Designer**
- **Cursor**: fill and border colour, size, glow, and a trail that is matching, none, or kept as it is.
- **Hit circles**: a white circle (osu! tints it with your combo colours), a coloured ring, and an approach circle.
- **Instafade**: circles and slider heads disappear the instant you hit them, with no fade or grow. Tick it in Elements > Circles (or Designer) and it is made from the selected skin's own circle, overlay and numbers; untick to undo. The circle moves into the number images, so every circle uses Combo1 and combos above 9 show only their last digit. The slider body still fades at its end, which osu!stable does itself.
- **Approach circle in its own colour**: osu! always tints the circle and the approach circle with the same combo colour. Tick this in Hit circles and the approach circle gets exactly the Approach colour, with any skin's circles (untick to undo). It makes the combo colours white and paints the colours into the images, so every circle uses Combo1, and maps with their own combo colours still tint both unless you ignore beatmap skins in osu!.
- **Hide in game**: hide the HP bar in one click.
- **Numbers**: hit circle and score numbers drawn in any font on your PC, with fill and outline colours.
- **Recolor**: tint any image element (judgements, spinner, scorebar...).
- Images are saved at `@2x` with a matching standard-size copy.

**skin.ini**
- Edit the name, author, cursor options, combo colours and slider colours, with a colour picker.
- Every other line in the file is kept as it is.

**Save**
- **Save as new skin** (Ctrl+S): creates a new folder in Skins. The base skin isn't changed.
- **Overwrite base**: changes the installed skin itself, after saving a backup zip in `backups/`.
- **Export .osk**: makes a file you can share. Double-clicking it imports it into osu!.

## Requirements

Windows 10 or 11. Nothing to install: it uses the PowerShell 5.1 and WPF that come with Windows.

## Usage

1. Download or clone this repo anywhere. Inside your osu! folder works too.
2. Double-click `skin-studio.bat`, or `osu-skin-studio.exe` if you have it. The exe is a small launcher with the app icon; keep it next to `skin-studio.ps1`. Build it yourself with `powershell -ExecutionPolicy Bypass -File tools\build-exe.ps1` (uses the C# compiler that comes with Windows).
3. It finds your Skins folder automatically (next to the script or in `%LOCALAPPDATA%\osu!\Skins`). If it can't, it asks you once and saves the answer in `settings.txt`. To use another one, click **Folder** next to "Your skins".

If Windows blocks the script after downloading, right-click `skin-studio.ps1`, open **Properties** and tick **Unblock**.

## Self-test

```
powershell -STA -ExecutionPolicy Bypass -File skin-studio.ps1 -SelfTest
```
This checks the skin.ini editing, element lookup, skin building and AI reply parsing without opening the window.

## Updating the screenshot

```
powershell -ExecutionPolicy Bypass -File tools\screenshot.ps1 [-Skin 'part of a skin name']
```
Opens the app, picks that skin and the Circles group, saves `docs/screenshot.png`, then closes it.

## Disclaimer

Not affiliated with osu! or ppy Pty Ltd. Skins you mix belong to their original creators, so credit them if you share the result.
