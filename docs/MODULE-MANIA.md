# Module: making an osu!mania skin

A step-by-step guide to every osu!mania part: what it is called, how big to draw it, which sounds it uses, and how to put it in a skin with **osu! skin studio**.

New to skinning? Read [Basics every skin part follows](MODULE.md#1-basics-every-skin-part-follows) first (PNG, `@2x`, animation frames). This guide only covers what is special about mania. Rules and sizes come from the osu! wiki ([osu!mania skinning](https://osu.ppy.sh/wiki/en/Skinning/osu%21mania), [skin.ini](https://osu.ppy.sh/wiki/en/Skinning/skin.ini)). Where the wiki gives no size, this guide says "suggested".

**Contents**

1. [How mania skins work](#1-how-mania-skins-work)
2. [Fastest start: take a look you like](#2-fastest-start-take-a-look-you-like)
3. [Notes](#3-notes)
4. [Hold notes](#4-hold-notes)
5. [Keys](#5-keys)
6. [Stage](#6-stage)
7. [Lights](#7-lights)
8. [Judgements and combo](#8-judgements-and-combo)
9. [Hitsounds](#9-hitsounds)
10. [Stage settings (skin.ini)](#10-stage-settings-skinini)
11. [Different looks per key count](#11-different-looks-per-key-count)
12. [Test it](#12-test-it)
13. [All files in one table](#13-all-files-in-one-table)

---

## 1. How mania skins work

**Three column types.** You don't draw a note for each column. osu! has three types, **1**, **2** and **S** (special, the middle), and spreads them over the columns:

| Keys | Columns | Keys | Columns |
|---|---|---|---|
| 1K | `S` | 6K | `1 2 1 1 2 1` |
| 2K | `1 1` | 7K | `1 2 1 S 1 2 1` |
| 3K | `1 S 1` | 8K | `1 2 1 2 2 1 2 1` |
| 4K | `1 2 2 1` | 9K | `1 2 1 2 S 2 1 2 1` |
| 5K | `1 2 S 2 1` | 10K and up | two stages next to each other |

So for a **4K** skin you only need types 1 and 2. For **5K, 7K, 9K** also draw S.

**The field is 480 high.** Every position and width in `skin.ini` uses a screen that is 480 units high, at any resolution. Images use a screen 768 px high (SD), so **1 unit = 1.6 px SD = 3.2 px HD (@2x)**. A column 30 units wide is 48 px SD, or 96 px HD.

**Notes and keys are stretched to the column width.** Draw them at any width you like; osu! resizes them. Draw them at the size they will have on screen (or larger) and they stay sharp.

**Use skin Version 2.5 or higher.** Some mania settings need it. In skin studio: **skin.ini** tab → `Version`. New skins from skin studio already use 2.7.

---

## 2. Fastest start: take a look you like

1. Pick your base skin on the left.
2. **Elements → Mania**. Choose your **Key count** (4K, 7K ...).
3. Click any part, for example `mania-note1`. The right panel lists every installed skin that has it.
4. Click **All** next to a skin: you get its complete mania look, with every image and its settings for every key count. The rest of your skin stays the same. **Undo** at the top brings your own back.
5. Now swap single parts: click one, then **Use** (another skin's version), **Import** (your own file) or **None** (hide it).
6. Move the mouse over the preview and play. Save with **Save as new skin**.

---

## 3. Notes

| File | Used for |
|---|---|
| `mania-note1` | normal note, column type 1 |
| `mania-note2` | normal note, column type 2 |
| `mania-noteS` | normal note, special column |

Can be animated: `mania-note1-0.png`, `mania-note1-1.png` ...

**Suggested size:** bar notes 256 x 82 px HD. Round or arrow notes 256 x 256 px HD (square, so they stay round).

**Step by step (bar notes)**

1. New image **256 x 82**, transparent background.
2. Draw a rounded rectangle that fills it, leaving 2–4 px at the left and right so notes in neighbouring columns don't touch.
3. White or a light colour for type 1. A clear second colour for type 2, and a third for S: you read the columns by colour.
4. Export as `mania-note1@2x.png`, then recolour for the others.

**In skin studio:** Elements → Mania → `mania-note1` → **Import**. For the other colours, import the same file, then **Designer → recolour** it.

**Notes look too flat or too tall?** Their height follows the image's shape at the column width. Change **Note height** in the stage settings instead of redrawing.

---

## 4. Hold notes

A hold note has three parts, for each column type:

| File | Part |
|---|---|
| `mania-note1H`, `mania-note2H`, `mania-noteSH` | **H**ead: the start |
| `mania-note1L`, `mania-note2L`, `mania-noteSL` | **L**ength: the body |
| `mania-note1T`, `mania-note2T`, `mania-noteST` | **T**ail: the end |

- **Head:** draw it like your normal note, so they match.
- **Body:** drawn as long as the hold. Suggested 256 px wide HD, a plain colour or a soft gradient. Animation frames only run while you hold it.
- **Tail:** optional. Without one, osu! uses the head. From skin Version 2.5 the tail is **flipped upside down**, so draw yours upside down, or add `NoteFlipWhenUpsideDownT: 0` to the `[Mania]` section.

**Step by step**

1. Save your normal note again as `mania-note1H@2x.png`.
2. New image **256 x 64**. Fill it with a darker or half-transparent version of the note's colour. Keep the same left and right edge as the note. Export as `mania-note1L@2x.png`.
3. Skip the tail for now. Look at the preview, and only draw one if the end looks wrong.

`NoteBodyStyle: 0` (**Hold body style** in the stage settings) stretches the body image over the whole hold. Other values repeat it. Gradients look best stretched; patterns look best repeated. The preview always stretches.

---

## 5. Keys

| File | When |
|---|---|
| `mania-key1`, `mania-key2`, `mania-keyS` | key not pressed |
| `mania-key1D`, `mania-key2D`, `mania-keySD` | key pressed (**D**own) |

**Size:** 50 x 107 px SD, **100 x 214 px HD**. Not animated.

**Step by step**

1. New image **100 x 214**. Draw the key, standing on the bottom edge: osu! places it at the bottom of the screen.
2. Export as `mania-key1@2x.png`.
3. Make it brighter or lower, and export as `mania-key1D@2x.png`. Keep both the same size, so the key doesn't jump.

**Want no keys?** Select all six (Ctrl+click) and choose **None**.

**Keys in the way of the notes?** Keys are drawn over the notes. Set **Keys under notes** to 1 to let the notes pass over them.

---

## 6. Stage

| File | What it is | Size |
|---|---|---|
| `mania-stage-left`, `mania-stage-right` | edges of the stage (or a character next to it) | up to 768 px high SD (1536 HD), always stretched to the full height |
| `mania-stage-hint` | the judgement line, at **Hit position** | stretched to the stage width |
| `mania-stage-light` | light above a pressed key | stretched to the column width, up to 768 px high SD |
| `mania-stage-bottom` | drawn over the bottom of the stage, in front of everything | not stretched, so make it as wide as your stage |
| `mania-warningarrow` | arrow shortly before the map starts | draw it pointing down |

**Background behind the notes:** no image needed. Set **Column background** in the stage settings. The fourth number is how solid it is: `0,0,0,200` is a dark see-through stage, `0,0,0,255` is solid black.

**Judgement line, step by step**

1. New image **256 x 16**, transparent.
2. Draw a white or coloured line through the middle, with a soft glow if you like.
3. Export as `mania-stage-hint@2x.png`.
4. osu! draws one more thin line on top. Set **Extra judgement line** to 0 to remove it.

**Light above the keys, step by step**

1. New image **128 x 768**.
2. White gradient: solid at the bottom, fading to transparent at the top.
3. Export as `mania-stage-light@2x.png`. Keep it **white**: osu! colours it with **Key light** (`ColourLight1` ...).

---

## 7. Lights

| File | When |
|---|---|
| `lightingN` | flash on the judgement line when you hit a note |
| `lightingL` | light on the judgement line while you hold a hold note |

- Their colours are **added** to what is behind them. Black disappears and bright colours glow, so a soft light on black or transparent both work.
- Usually animated: `lightingN-0.png`, `lightingN-1.png` ...
- They grow with the column. `LightingNWidth` and `LightingLWidth` in `skin.ini` set their own width.

**Step by step:** new image **256 x 256**, a soft white or coloured glow in the centre, export as `lightingN@2x.png`. One image is enough; osu! fades it out.

**Too bright?** Choose **None** for both. Many players do.

---

## 8. Judgements and combo

| File | Judgement |
|---|---|
| `mania-hit300g` | MAX, the best one (rainbow 300) |
| `mania-hit300` | 300 |
| `mania-hit200` | 200 |
| `mania-hit100` | 100 |
| `mania-hit50` | 50 |
| `mania-hit0` | miss |

- Suggested height: 60–100 px HD. They show in the middle of the stage, at **Judgement (Y)** (`ScorePosition`).
- Can be animated. **`mania-hit300-0.png` wins over `mania-hit300.png`**, so remove old frames when you replace an image by hand. Skin studio does that for you.
- **Only want to see mistakes?** Choose **None** for `mania-hit300g` and `mania-hit300`.
- The **combo number** uses the same digits as osu! (`score-0` ... `score-9`, in **Numbers**). Set its height with **Combo (Y)**.
- `comboburst-mania`: a picture that slides in at combo milestones. Up to 768 px high SD. More than one: `comboburst-mania-0.png`, `comboburst-mania-1.png` ...

---

## 9. Hitsounds

**osu!mania has no hitsound files of its own.** It plays the same files as osu!, so changing one changes both modes:

| Sound | When it plays in mania |
|---|---|
| `normal-hitnormal`, `soft-hitnormal`, `drum-hitnormal` | every note. The map picks the set: normal, soft or drum |
| `...-hitwhistle`, `...-hitfinish`, `...-hitclap` | extra sound on notes where the mapper added one |
| `...-sliderslide` | only on maps made for osu! that are converted to mania, while you hold |
| `combobreak` | losing a combo of 20 or more |
| `comboburst` | combo milestones |

- **Hold notes** play their sound when you press them. The end is silent in normal mania maps.
- `slidertick`, spinner and `taiko-...` sounds are not used by mania maps.
- **Keysounded maps** bring their own sounds. Your skin's hitsounds don't play on those notes.

**Tips for mania**

- Use a **short, quiet** `hitnormal`. A 7K map can play over 20 notes a second, and long sounds turn into noise.
- Cut all silence at the start (no more than 5 ms), or your timing feels late.
- Change `normal`, `soft` **and** `drum`. Otherwise the sound changes from map to map.

**In skin studio:** Elements → Mania, scroll down to **Hitsounds osu!mania plays**. Press ▶ to listen. Select several with Ctrl+click and **Import** one file into all of them. **All** next to a skin takes all its mania hitsounds. How to record and cut sounds: [Hitsounds and other sounds](MODULE.md#14-hitsounds-and-other-sounds).

---

## 10. Stage settings (skin.ini)

**Elements → Mania → Show stage settings.** They belong to the key count you picked, so set 4K and 7K separately. Empty = osu!'s default, shown in grey. The preview follows while you type.

| In skin studio | In skin.ini | Default | What it does |
|---|---|---|---|
| Column width | `ColumnWidth` | 30 | one number for all columns, or a list: `40,30,30,40` |
| Stage position (X) | `ColumnStart` | 136 | where the first column begins, from the left |
| Hit position (Y) | `HitPosition` | 402 | judgement line. Higher number = lower on screen |
| Light position (Y) | `LightPosition` | 413 | bottom of the key light |
| Judgement (Y) | `ScorePosition` | 300 | where 300 / miss show up |
| Combo (Y) | `ComboPosition` | 111 | combo number |
| Note height | `WidthForNoteHeightScale` | narrowest column | notes get the height they would have in a column this wide |
| Gap between columns | `ColumnSpacing` | 0 | space between the columns |
| Column lines | `ColumnLineWidth` | 2 | 0 = no lines |
| Bar line height | `BarlineHeight` | 1.2 | line for every bar of the song, 0 = none |
| Extra judgement line | `JudgementLine` | 1 | thin line over the stage hint |
| Keys under notes | `KeysUnderNotes` | 0 | 1 = notes pass over the keys |
| Hold body style | `NoteBodyStyle` | | 0 = stretch, other values repeat the image |
| Upside down | `UpsideDown` | 0 | 1 = notes always go up |
| Special lane | `SpecialStyle` | 0 | for 6K, 8K ...: 1 = left lane is S, 2 = right lane |
| Column background | `Colour1` ... | 0,0,0,255 | `R,G,B,solidness` |
| Key light | `ColourLight1` ... | 55,255,255 | colour of `mania-stage-light` |

**Centre the stage:** on a 16:9 screen the field is 853 wide. `ColumnStart = (853 - keys x column width) / 2`. For 4K with width 60: (853 - 240) / 2 = **306**.

**By hand:** every key count needs its own section, and the `Keys:` line is required:

```ini
[Mania]
Keys: 4
ColumnStart: 306
ColumnWidth: 60,60,60,60
HitPosition: 432

[Mania]
Keys: 7
ColumnWidth: 45,45,45,45,45,45,45
```

---

## 11. Different looks per key count

`skin.ini` can give any column its own image, so 4K can use arrows while 7K uses bars:

```ini
[Mania]
Keys: 4
NoteImage0: arrows\left
NoteImage1: arrows\down
NoteImage2: arrows\up
NoteImage3: arrows\right
KeyImage0: arrows\key-left
KeyImage0D: arrows\key-left-pressed
```

- Columns count from **0** here (colours count from 1). Leave out `.png`.
- `NoteImage0H`, `NoteImage0L`, `NoteImage0T` are head, body and tail. `StageHint`, `StageLeft`, `StageRight`, `StageLight`, `StageBottom`, `LightingN`, `LightingL`, `WarningArrow`, `Hit300g` ... replace the stage parts and judgements.
- Skin studio **reads and keeps** these lines. If you change `mania-note1` in skin studio, your new image is used in **every** type 1 column of every key count, so the lines that pointed those columns elsewhere are removed on save.

---

## 12. Test it

1. In skin studio, pick your key count and move the mouse over the preview. Play with osu!'s default keys: 4K `D F J K`, 7K `S D F Space J K L`. Or click a column. Hold the long notes. From 10K up the preview plays itself.
2. **Play pace** under the preview changes the note speed. Wheel to zoom.
3. **Save as new skin**, select it in osu!, switch to osu!mania, and play a map. After saving again, press **Ctrl + Alt + Shift + S** in osu! to reload the skin.

**Check in osu!**

- Can you tell the columns apart at your scroll speed?
- Is the judgement line where you look? Move **Hit position**, not the image.
- Do the judgements cover the notes? Move **Judgement (Y)** or hide the 300s.
- Is the stage centred on your screen? See the formula above.

**Something doesn't change in osu!?** The skin probably points to another file in its `[Mania]` section (see [11](#11-different-looks-per-key-count)), or an old animation frame wins. Making the change in skin studio fixes both.

---

## 13. All files in one table

| Group | Files | Animated |
|---|---|---|
| Notes | `mania-note1`, `mania-note2`, `mania-noteS` | yes |
| Hold start | `mania-note1H`, `mania-note2H`, `mania-noteSH` | yes |
| Hold body | `mania-note1L`, `mania-note2L`, `mania-noteSL` | yes, while held |
| Hold end | `mania-note1T`, `mania-note2T`, `mania-noteST` | yes |
| Keys | `mania-key1`, `mania-key2`, `mania-keyS`, pressed: `mania-key1D`, `mania-key2D`, `mania-keySD` | no |
| Stage | `mania-stage-left`, `mania-stage-right`, `mania-stage-hint`, `mania-warningarrow` | no |
| | `mania-stage-bottom`, `mania-stage-light` | yes |
| Lights | `lightingN`, `lightingL` | yes |
| Judgements | `mania-hit300g`, `mania-hit300`, `mania-hit200`, `mania-hit100`, `mania-hit50`, `mania-hit0` | yes |
| Combo burst | `comboburst-mania` | no, numbered files are extra pictures |
| Sounds | `normal-`, `soft-`, `drum-` + `hitnormal`, `hitwhistle`, `hitfinish`, `hitclap`, `sliderslide`; `combobreak`, `comboburst` | |

If you used parts from other people's skins, **credit them** when you share.
