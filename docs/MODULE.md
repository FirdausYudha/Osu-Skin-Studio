# Module: making osu! skin parts from scratch

A step-by-step guide to drawing and recording your own skin parts, with the sizes osu! expects, and how to put each one into a skin with **osu! skin studio**.

Sizes and rules come from the [osu! wiki skinning pages](https://osu.ppy.sh/wiki/en/Skinning). When the wiki gives no size, this guide says so and suggests a common size instead.

**Contents**

1. [Basics every skin part follows](#1-basics-every-skin-part-follows)
2. [Tools](#2-tools)
3. [The workflow in skin studio](#3-the-workflow-in-skin-studio)
4. [Hit circles](#4-hit-circles)
5. [Approach circle](#5-approach-circle)
6. [Hit circle numbers](#6-hit-circle-numbers)
7. [Sliders](#7-sliders)
8. [Cursor and trail](#8-cursor-and-trail)
9. [Judgements (300, 100, 50, miss)](#9-judgements-300-100-50-miss)
10. [HP bar](#10-hp-bar)
11. [Key overlay](#11-key-overlay)
12. [Spinner](#12-spinner)
13. [Screens and menus](#13-screens-and-menus)
14. [Hitsounds and other sounds](#14-hitsounds-and-other-sounds)
15. [skin.ini settings](#15-skinini-settings)
16. [Testing and sharing](#16-testing-and-sharing)

**Making an osu!mania skin?** Notes, keys, stage, lights, hitsounds and `[Mania]` settings have their own guide: [osu!mania module](MODULE-MANIA.md).

---

## 1. Basics every skin part follows

**A skin is a folder** in `osu!\Skins`. Every part is a file with a fixed name, like `hitcircle.png` or `normal-hitclap.wav`. osu! finds parts only by their file name.

**Two sizes: SD and HD (@2x)**

| | File name | Size |
|---|---|---|
| SD (standard) | `hitcircle.png` | the size in this guide |
| HD | `hitcircle@2x.png` | exactly **double** the SD size |

- osu! uses the `@2x` file on screens 800 px tall or more, and the SD file otherwise.
- Always make the HD version. **Skin studio saves your image as `@2x` and creates the SD copy for you**, so draw everything at the @2x size.
- In this guide, sizes are written as **SD (HD)**, for example **128 x 128 (256 x 256)**.

**Images**

- Use **PNG** with a **transparent background**. The one exception is `menu-background`, which must be **JPG**.
- Leave transparent padding where an element needs room to line up or grow (hit circles, cursor).
- Animations are numbered frames: `hit300-0.png`, `hit300-1.png`, … (sliderb is the exception: `sliderb0.png`, `sliderb1.png`, with no hyphen).

**Missing vs empty**

| You… | osu! shows |
|---|---|
| leave the file out | **osu!'s default** for that part |
| use a fully transparent image / silent sound | **nothing** |

To remove something you dislike (cursor trail, 300s, HP bar, a sound), it has to be *empty*, not deleted. In skin studio, choose **None** for that element (see [section 3](#3-the-workflow-in-skin-studio)).

---

## 2. Tools

All free:

| For | Tool |
|---|---|
| Images | [Krita](https://krita.org), [GIMP](https://www.gimp.org), or [Photopea](https://www.photopea.com) (runs in the browser) |
| Sounds | [Audacity](https://www.audacityteam.org) |
| Testing | osu! itself, plus skin studio's preview |

**New image, every time:**

1. File → New, at the **@2x size** from the table for that part.
2. Background: **transparent**.
3. Draw, centred unless the part says otherwise.
4. Export as **PNG**, for example `hitcircle@2x.png`.

---

## 3. The workflow in skin studio

1. **Pick a base** (left panel).
   - **Starter template**: generated cursor, hit circles and numbers to build on.
   - **Blank**: everything starts as osu!'s default.
   - **Your skins**: start from a skin you have, and change only parts of it.
2. **Change parts** (middle).
   - **Elements** tab: click a part. The right panel lists every choice for it:
     - **None**: hide it in game (blank image or silent sound).
     - **every installed skin that has it**: click **Use**, or **All** to take the whole group from that skin.
     - **Import**: use a file you made with this guide.
   - **Designer** tab: generate a cursor, hit circles (with optional **instafade**), numbers, recolour any image, hide the HP bar, or let the **AI theme** pick colours.
   - **skin.ini** tab: name, author, combo colours, slider colours and more.
3. **Check it.**
   - The **preview** shows your hit circle, number, approach circle and cursor. Click it (or press **Z / X**) to hear your hitsound.
   - **Missing parts** lists what the skin lacks and which images have no `@2x` version.
4. **Save.** **Save as new skin** (Ctrl+S), **Export .osk** to share, or **Overwrite base** (a backup is made first).

---

## 4. Hit circles

| File | SD (HD) | Notes |
|---|---|---|
| `hitcircle` | 128 x 128 (256 x 256) | circle about 118 px (236 px HD) inside the file |
| `hitcircleoverlay` | 128 x 128 (256 x 256) | drawn on top: rings, shine, border |

**How osu! colours circles:** it **tints** `hitcircle` with the current combo colour. A white circle becomes exactly the combo colour, a grey one becomes a darker shade. So:

- `hitcircle` = **white or light grey** body (colour comes from Combo1–8 in skin.ini).
- `hitcircleoverlay` = the parts that should *not* change colour (white ring, dark outline).

**Step by step (image editor)**

1. New image **256 x 256**, transparent.
2. Draw a white filled circle, **236 px** wide, centred (leave about 10 px of space around it, because circles grow when hit).
3. Export `hitcircle@2x.png`.
4. New image **256 x 256** again. Draw only a ring (for example 14 px thick) on the same 236 px circle. Export `hitcircleoverlay@2x.png`.

**In skin studio:** Elements → Circles → `hitcircle` → **Import**. Same for `hitcircleoverlay`. Or skip the editor: **Designer → Hit circles** → pick ring colour and width → **Generate & use**.

**Instafade** (circle vanishes the instant you hit it, with no fade or grow): tick **Instafade** in Elements → Circles. It works on any skin's own circles and slider heads. Skin studio draws the circle into the number images (which osu! removes instantly on hit) and leaves `hitcircle` and `hitcircleoverlay` empty. It also removes `sliderstartcircle` and `sliderstartcircleoverlay`, so slider heads behave like circles, and sets `Version` to 2.0 if it was lower, because older skin versions fade the numbers. The slider body still fades out when the slider ends: osu!stable draws that itself and no skin can change it. A darker `SliderBorder` in skin.ini makes it less visible. By hand: osu! draws the numbers at 80% size, so a 256 px circle must be 320 px in `default-0@2x.png` ... `default-9@2x.png`, with `HitCircleOverlap` set to half the image width (160).

- Every circle uses the Combo1 colour, because osu! doesn't tint numbers.
- Combos above 9 show only their last digit.

**Don't want it?** Choose **None** to hide it. A part left empty shows nothing; a missing one shows osu!'s default.

---

## 5. Approach circle

| File | SD (HD) | Notes |
|---|---|---|
| `approachcircle` | 126 x 126 (252 x 252) | tinted with the combo colour; shrinks onto the hit circle |

**Step by step**

1. New image **252 x 252**, transparent.
2. Draw a **white ring** (about 6–8 px thick) touching the edges.
3. Export `approachcircle@2x.png`.

Keep it white, so osu! colours it to match each combo.

**In skin studio:** Elements → Circles → `approachcircle` → **Import**, or Designer → Hit circles (the **Approach** colour).

**A different colour from the hit circle:** osu! multiplies both images by the combo colour, so you can't set this in `skin.ini`. The workaround: make every `ComboN` `255,255,255` (white changes nothing) and paint the colours into `hitcircle` and `approachcircle` yourself. Set `SliderTrackOverride` too, or slider bodies turn white. Skin studio does all of it: Designer -> Hit circles -> **Approach circle in its own colour**.

---

## 6. Hit circle numbers

| Files | Size | Notes |
|---|---|---|
| `default-0` … `default-9` | no official size; about 40 px tall SD (80 px HD) fits most circles | centred on the circle, drawn at **0.8x** |

**Step by step**

1. For each digit 0–9: new image just big enough for the digit (for example 60 x 80 HD), transparent.
2. Write the digit in your font. A dark outline keeps it readable on every combo colour.
3. Export `default-0@2x.png` … `default-9@2x.png`.

Related skin.ini settings: `HitCircleOverlap` (gap between digits; default -2) and `HitCirclePrefix` (folder/name prefix; default `default`).

**In skin studio:** Designer → Numbers → choose any installed font, fill and outline → **Generate & use**. It also makes the score numbers (`score-0…9`, `score-x`, `score-percent`, `score-comma`, `score-dot`).

---

## 7. Sliders

| File | SD (HD) | Notes |
|---|---|---|
| `sliderstartcircle` (+`overlay`) | 128 x 128 (256 x 256) | slider head; uses `hitcircle` if missing |
| `sliderb0`, `sliderb1`, … | 118 x 118 (236 x 236) | the ball that travels; frames have no hyphen |
| `sliderfollowcircle` | 256 x 256 (512 x 512) | ring around the ball while you hold it |
| `reversearrow` | 128 x 128 (256 x 256) | **must point right**; osu! rotates it |
| `sliderscorepoint` | 16 x 16 (32 x 32) | the slider ticks |
| `followpoint` | no official size, often 128 x 30 (256 x 60) | the guide line (or dots/arrows) from one circle to the next; **point right**, osu! rotates it. Usually animated: `followpoint-0.png`, `followpoint-1.png`, ... |

**Slider body colour** is not an image: set it in skin.ini.

- `SliderBorder`: edge colour (default white).
- `SliderTrackOverride`: one colour for every slider body (empty = use the combo colour).

**Step by step (slider ball)**

1. New image **236 x 236**, transparent, draw the ball centred.
2. Export `sliderb0@2x.png`. For an animation, add `sliderb1@2x.png`, `sliderb2@2x.png`, …

**In skin studio:** Elements → Circles → pick the part → **Import**, **Use** one from your skins, or **None**. Colours are in the **skin.ini** tab.

---

## 8. Cursor and trail

| File | Size | Notes |
|---|---|---|
| `cursor` | no official size; 64 x 64 SD (128 x 128 HD) is common | centred when `CursorCentre: 1` |
| `cursortrail` | no official size; same as or smaller than the cursor | drawn behind the cursor |
| `cursormiddle` | no official size | on top of the cursor; doesn't rotate or grow; makes the trail continuous |
| `cursor-smoke` | no official size | the smoke you draw while holding the smoke key |

**Step by step**

1. New image **128 x 128**, transparent.
2. Draw the cursor **centred** (a dot, ring or crosshair). A soft glow around it looks good on dark backgrounds.
3. Export `cursor@2x.png`.
4. For the trail: copy the cursor, make it smaller and a bit transparent, export `cursortrail@2x.png`.

Related skin.ini settings: `CursorCentre` (1 = centred), `CursorExpand` (grow on click), `CursorRotate` (spin).

**No cursor trail:** choose **None** for `cursortrail` (and `cursormiddle`). Or in Designer → Cursor, set **Cursor trail** to **None**.

**In skin studio:** Designer → Cursor → colours, size, glow, trail (Matching / None / Keep) → **Generate & use**.

---

## 9. Judgements (300, 100, 50, miss)

| Files | Size | Notes |
|---|---|---|
| `hit300`, `hit100`, `hit50`, `hit0` | no official size; about 128 px wide SD is common | `hit0` is the miss |
| `hit300g`, `hit300k`, `hit100k` | same | geki / katu variants (end of combo) |

- Animatable: `hit300-0.png`, `hit300-1.png`, … play once at 60 FPS and hold the last frame.
- Many players hide 300s so only mistakes show: choose **None** for `hit300`, `hit300g` and `hit300k`.

**In skin studio:** Elements → Judgements → **Use**, **Import**, or **None**. Designer → **Recolor** can tint any of them.

---

## 10. HP bar

| File | Size | Notes |
|---|---|---|
| `scorebar-bg` | no size limit | the empty bar / frame |
| `scorebar-colour` | at most 120 px tall | the fill; animatable `scorebar-colour-0, -1, …` |
| `scorebar-ki`, `scorebar-kidanger`, `scorebar-kidanger2` | no official size | the marker at the end of the fill (normal, low, very low HP) |
| `scorebar-marker` | no official size | replaces the three ki images if present |

**Hide the HP bar:** Designer → **Hide in game** → **Hide HP bar** (it sets all six parts to None).

**In skin studio:** Elements → Interface → the `scorebar-…` parts.

---

## 11. Key overlay

The K1 K2 M1 M2 counters on the right side of the screen (turn them on in osu!'s options).

| File | SD (HD) | Notes |
|---|---|---|
| `inputoverlay-key` | 43 x 46 (86 x 92) | one key; keep it **white or light**: osu! colours it when pressed |
| `inputoverlay-background` | 193 x 55 (386 x 110) | the strip behind the keys; osu! turns it 90° |

The counter text colour is `InputOverlayText` in the **skin.ini** tab.

**In skin studio:** Elements → Interface → `inputoverlay-key` / `inputoverlay-background` → **Import**, **Use**, **None**, or Designer → **Recolor**.

---

## 12. Spinner

| File | SD | Notes |
|---|---|---|
| `spinner-approachcircle` | 384 x 384 | shrinks while you spin |
| `spinner-circle` | no official size | the circle you spin, centred |
| `spinner-background` | 1024 x 702 | including it switches osu! to the old spinner style |
| `spinner-clear`, `spinner-spin` | no official size | "Clear!" and "Spin!" text |

**In skin studio:** Elements → Interface → `spinner-…`.

---

## 13. Screens and menus

| File | SD | Notes |
|---|---|---|
| `menu-background` | 1366 x 768, **JPG** | main menu background (needs osu!supporter) |
| `pause-overlay` | 1366 x 768 | pause screen; not stretched |
| `fail-background` | 1366 x 768 | fail screen; stretched |
| `ranking-panel` | up to 666 px tall | results panel |
| `menu-back` | 200 x 214 | back button; animatable |
| `play-skip` | no official size | Skip button, bottom right |
| `count1`, `count2`, `count3`, `go`, `ready` | no official size | countdown text |
| `section-pass`, `section-fail` | no official size | shown in long breaks |

For full-screen images, design at **1366 x 768** and keep important things away from the edges (wider screens crop or stretch).

---

## 14. Hitsounds and other sounds

**Formats:** `.wav` (best for short hitsounds), `.ogg` or `.mp3`.

**Hitsound rules**

- The sound must start **immediately**: no more than **5 ms** of silence at the start, or your clicks will feel late.
- Keep hitsounds short (usually under half a second).
- `failsound` should end before the fail animation (about 5 s).

**Step by step (Audacity)**

1. Open or record your sound.
2. Zoom in at the start and **delete all silence** before the sound begins.
3. Effect → **Normalize** so it isn't too loud or too quiet compared with other sounds.
4. Trim the end where it fades out.
5. File → Export → **WAV** (signed 16-bit; 44100 Hz is a safe, common choice). Name it after the sound, for example `normal-hitclap.wav`.

**Which sound is which**

| Sound | When it plays |
|---|---|
| `normal-hitnormal` | every hit (the main click sound) |
| `normal-hitclap`, `-hitwhistle`, `-hitfinish` | extra sounds the map adds on some notes |
| `soft-…`, `drum-…` | the same, for maps using the soft or drum set |
| `…-slidertick`, `…-sliderslide`, `…-sliderwhistle` | slider ticks and the sound while sliding |
| `spinnerspin`, `spinnerbonus` | spinning, and bonus points |
| `combobreak` | when you lose a combo |
| `failsound` | when you fail (death sound) |
| `applause` | results screen |
| `taiko-…`, `nightcore-…` | osu!taiko hits, and the Nightcore mod beat |
| `menu-…`, `pause-…`, `click-…`, `match-…` | menus, pause screen, buttons, multiplayer |

**Mute a sound:** choose **None**. Skin studio uses a silent file, so osu! plays nothing (a missing file would play osu!'s default).

**In skin studio:** Elements → Hitsounds / Taiko & nightcore / Game sounds / Menu sounds. Every tile has ▶ to listen. Select one to compare every skin's version, **Import** yours, or choose **None**. Click the preview (or press Z / X) to hear your hitnormal; hold Ctrl for clap, Shift for finish, Alt for whistle.

---

## 15. skin.ini settings

`skin.ini` is a text file in the skin folder. Skin studio's **skin.ini** tab edits the common settings and keeps every other line as it is.

| Setting | Default | What it does |
|---|---|---|
| `Name`, `Author` | | shown in osu!'s skin list |
| `Version` | | which skin features osu! uses; skin studio writes `2.7` for new skins |
| `CursorCentre` | 1 | 1 = cursor image centred, 0 = top-left corner is the tip |
| `CursorExpand` | 1 | cursor grows while clicking |
| `CursorRotate` | 1 | cursor spins |
| `Combo1` … `Combo8` | | combo colours as `R,G,B` |
| `SliderBorder` | 255,255,255 | slider edge colour |
| `SliderTrackOverride` | (combo colour) | one colour for every slider body |
| `SliderBallFlip` | 1 | flip the slider ball when it turns around |
| `AllowSliderBallTint` | 0 | 1 = colour the slider ball with the combo colour |
| `HitCircleOverlap` | -2 | overlap between digits of a combo number |
| `HitCircleOverlayAboveNumber` | 1 | 0 = draw the overlay under the number |
| `InputOverlayText` | 0,0,0 | key overlay counter colour |

---

## 16. Testing and sharing

1. In skin studio: check **Missing parts**, look at the preview, tap it for the hitsound.
2. **Save as new skin** (Ctrl+S).
3. In osu!: Options → Skin → pick your skin.
4. Changed something? Save again in skin studio, then press **Ctrl + Alt + Shift + S** in osu! to reload the skin without restarting.
5. Test with a map you know well: check circle visibility, approach circle readability, the cursor on dark and bright backgrounds, and that hitsounds feel on time.
6. Share with **Export .osk**. Anyone can double-click the file to import it.

If you used parts from other people's skins, **credit them** when you share.
