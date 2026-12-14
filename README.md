# osu! skin studio

Build your own **osu! stable** skin by mixing parts of the skins you already have, importing your own sounds and images, or generating new ones.

It's a separate window that only reads and writes files in your Skins folder. It never touches the game client.

## Features

**Mix & match**
- Choose a base skin, or start blank from osu!'s default.
- About 110 elements in 8 groups: hitsounds, game sounds, menu sounds, circles, cursor, judgements, numbers and interface.
- Select an element to see every installed skin that has it, with sound previews and thumbnails. Click **Use** to take it.
- **Import file...** to use your own `.wav` / `.ogg` / `.mp3` or `.png`.

**Designer**
- **Cursor**: fill and border colour, size, glow, and an optional matching trail.
- **Hit circles**: a white circle (osu! tints it with your combo colours), a coloured ring, and an approach circle.
- **Numbers**: hit circle and score numbers drawn in any font on your PC, with fill and outline colours.
- **Recolor**: tint any image element (judgements, spinner, scorebar...).
- Images are saved at `@2x` with a matching standard-size copy.

**skin.ini**
- Edit the name, author, cursor options, combo colours and slider colours, with a colour picker.
- Every other line in the file is kept as it is.

**Save**
- **Save as new skin**: creates a new folder in Skins. The base skin isn't changed.
- **Overwrite base**: changes the installed skin itself, after saving a backup zip in `backups/`.
- **Export .osk**: makes a file you can share. Double-clicking it imports it into osu!.

## Requirements

Windows 10 or 11. Nothing to install: it uses the PowerShell 5.1 and WPF that come with Windows.

## Usage

1. Download or clone this repo anywhere. Inside your osu! folder works too.
2. Double-click `skin-studio.bat`.
3. It finds your Skins folder automatically (next to the script or in `%LOCALAPPDATA%\osu!\Skins`). If it can't, it asks you once and saves the answer in `settings.txt`.

If Windows blocks the script after downloading, right-click `skin-studio.ps1`, open **Properties** and tick **Unblock**.

## Self-test

```
powershell -STA -ExecutionPolicy Bypass -File skin-studio.ps1 -SelfTest
```
This checks the skin.ini editing, element lookup and skin building without opening the window.

## Disclaimer

Not affiliated with osu! or ppy Pty Ltd. Skins you mix belong to their original creators, so credit them if you share the result.
