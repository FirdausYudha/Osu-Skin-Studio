# osu! skin studio: mix and match elements from your installed skins, import your own files,
# generate cursors / hit circles / numbers, edit skin.ini, then save as a new skin, overwrite one, or export .osk.
param([switch]$SelfTest)   # -SelfTest runs the logic checks without opening the window

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.IO.Compression.FileSystem, Microsoft.VisualBasic
Add-Type @'
public static class Px {
    // recolor BGRA pixels toward a tint, keeping brightness and alpha
    public static void Tint(byte[] p, byte r, byte g, byte b, double k) {
        for (int i = 0; i < p.Length; i += 4) {
            double l = (p[i] * 0.114 + p[i + 1] * 0.587 + p[i + 2] * 0.299) / 255.0;
            p[i]     = (byte)(p[i]     * (1 - k) + b * l * k);
            p[i + 1] = (byte)(p[i + 1] * (1 - k) + g * l * k);
            p[i + 2] = (byte)(p[i + 2] * (1 - k) + r * l * k);
        }
    }
    // bytes of picture data in a PNG (its IDAT chunks): blank frames score low even when stuffed with metadata
    public static long Ink(byte[] d) {
        if (d.Length < 8 || d[0] != 0x89) return d.Length;
        long sum = 0;
        for (long i = 8; i + 8 <= d.Length; ) {
            long n = ((long)d[i] << 24) | ((long)d[i + 1] << 16) | ((long)d[i + 2] << 8) | d[i + 3];
            if (d[i + 4] == 'I' && d[i + 5] == 'D') sum += n;
            i += 12 + n;
        }
        return sum;
    }
    // multiply by a colour, the way osu! applies combo colours (white = unchanged)
    public static void Mul(byte[] p, byte r, byte g, byte b) {
        for (int i = 0; i < p.Length; i += 4) {
            p[i] = (byte)(p[i] * b / 255); p[i + 1] = (byte)(p[i + 1] * g / 255); p[i + 2] = (byte)(p[i + 2] * r / 255);
        }
    }
    // paint in exactly this colour, keeping the shading: the brightest visible pixel gets the full colour
    public static void Paint(byte[] p, byte r, byte g, byte b) {
        double max = 1;
        for (int i = 0; i < p.Length; i += 4) if (p[i + 3] > 8) max = System.Math.Max(max, p[i] * 0.114 + p[i + 1] * 0.587 + p[i + 2] * 0.299);
        for (int i = 0; i < p.Length; i += 4) {
            double l = System.Math.Min(1, (p[i] * 0.114 + p[i + 1] * 0.587 + p[i + 2] * 0.299) / max);
            p[i] = (byte)(b * l + 0.5); p[i + 1] = (byte)(g * l + 0.5); p[i + 2] = (byte)(r * l + 0.5);
        }
    }
    [System.Runtime.InteropServices.DllImport("dwmapi.dll")]
    static extern int DwmSetWindowAttribute(System.IntPtr h, int attr, ref int value, int size);
    // dark title bar (Windows 10/11) coloured like the window (Windows 11)
    public static void DarkTitle(System.IntPtr h, int colorref) {
        int on = 1; DwmSetWindowAttribute(h, 20, ref on, 4);
        DwmSetWindowAttribute(h, 35, ref colorref, 4);
    }
    // own taskbar identity: without it Windows groups the window under powershell.exe and shows PowerShell's icon
    [System.Runtime.InteropServices.DllImport("shell32.dll", CharSet = System.Runtime.InteropServices.CharSet.Unicode)]
    public static extern int SetCurrentProcessExplicitAppUserModelID(string id);
}
'@


$CATALOG = [ordered]@{
    # every osu!stable sound from the osu! wiki (Skinning/Sounds); lazer-only and disabled ones are left out
    'Hitsounds'   = @(foreach ($set in 'normal', 'soft', 'drum') {
                        foreach ($s in 'hitnormal', 'hitclap', 'hitwhistle', 'hitfinish', 'slidertick', 'sliderslide', 'sliderwhistle') { "$set-$s" }
                    }) + 'spinnerspin', 'spinnerbonus'
    'Taiko & nightcore' = @(foreach ($set in 'normal', 'soft', 'drum') {
                        foreach ($s in 'hitnormal', 'hitclap', 'hitwhistle', 'hitfinish') { "taiko-$set-$s" }
                    }) + 'nightcore-kick', 'nightcore-clap', 'nightcore-hat', 'nightcore-finish'
    'Game sounds' = 'combobreak', 'failsound', 'sectionpass', 'sectionfail', 'comboburst', 'applause', 'pause-loop',
                    'count', 'count3s', 'count2s', 'count1s', 'gos', 'readys'
    'Menu sounds' = 'welcome', 'seeya', 'heartbeat', 'menuhit', 'menuclick', 'menuback', 'click-short', 'click-short-confirm', 'click-close',
                    'check-on', 'check-off', 'select-expand', 'select-difficulty', 'shutter', 'sliderbar', 'metronomelow',
                    'back-button-click', 'back-button-hover',
                    @(foreach ($m in 'play', 'edit', 'options', 'exit', 'freeplay', 'multiplayer', 'direct', 'back') { "menu-$m-click"; "menu-$m-hover" }),
                    'pause-hover', 'pause-continue-click', 'pause-continue-hover', 'pause-retry-click', 'pause-retry-hover', 'pause-back-click', 'pause-back-hover',
                    'key-press-1', 'key-press-2', 'key-press-3', 'key-press-4', 'key-delete', 'key-movement', 'key-confirm',
                    'match-join', 'match-leave', 'match-ready', 'match-notready', 'match-confirm', 'match-start'
    'Circles'     = 'hitcircle', 'hitcircleoverlay', 'approachcircle', 'sliderstartcircle', 'sliderstartcircleoverlay',
                    'sliderb0', 'sliderfollowcircle', 'reversearrow', 'sliderscorepoint', 'followpoint', 'lighting'
    'Cursor'      = 'cursor', 'cursortrail', 'cursormiddle', 'cursor-smoke'
    'Judgements'  = 'hit0', 'hit50', 'hit100', 'hit100k', 'hit300', 'hit300k', 'hit300g'
    'Numbers'     = @(0..9 | ForEach-Object { "default-$_" }) + @(0..9 | ForEach-Object { "score-$_" }) +
                    'score-x', 'score-percent', 'score-comma', 'score-dot'
    'Interface'   = 'scorebar-bg', 'scorebar-colour', 'scorebar-ki', 'scorebar-kidanger', 'scorebar-kidanger2', 'scorebar-marker',
                    'inputoverlay-key', 'inputoverlay-background', 'play-skip', 'play-unranked', 'play-warningarrow',
                    'spinner-circle', 'spinner-background', 'spinner-approachcircle', 'spinner-clear', 'spinner-spin',
                    'count1', 'count2', 'count3', 'go', 'ready', 'section-pass', 'section-fail',
                    'pause-overlay', 'fail-background', 'ranking-panel', 'menu-back', 'menu-background', 'welcome_text'
}
$CATALOG['Menu sounds'] = @($CATALOG['Menu sounds'] | ForEach-Object { $_ })   # flatten the nested menu-* list
$SOUND_GROUPS = 'Hitsounds', 'Taiko & nightcore', 'Game sounds', 'Menu sounds'
$soundKeys = [Collections.Generic.HashSet[string]]::new()
foreach ($c in $SOUND_GROUPS) { foreach ($k in $CATALOG[$c]) { [void]$soundKeys.Add($k) } }

$INI_FIELDS = @(
    @{ K = 'Name'; S = 'General' }, @{ K = 'Author'; S = 'General' },
    @{ K = 'CursorCentre'; S = 'General'; Hint = '1 = cursor image centred, 0 = top-left' },
    @{ K = 'CursorExpand'; S = 'General'; Hint = '1 = cursor grows while clicking' },
    @{ K = 'CursorRotate'; S = 'General'; Hint = '1 = cursor spins' },
    @{ K = 'Combo1'; S = 'Colours'; Color = $true }, @{ K = 'Combo2'; S = 'Colours'; Color = $true },
    @{ K = 'Combo3'; S = 'Colours'; Color = $true }, @{ K = 'Combo4'; S = 'Colours'; Color = $true },
    @{ K = 'SliderBorder'; S = 'Colours'; Color = $true },
    @{ K = 'SliderTrackOverride'; S = 'Colours'; Color = $true; Hint = 'empty = use combo colour' },
    @{ K = 'InputOverlayText'; S = 'Colours'; Color = $true; Hint = 'K1 K2 M1 M2 key counter text' }
)
$HP_BAR = 'scorebar-bg', 'scorebar-colour', 'scorebar-ki', 'scorebar-kidanger', 'scorebar-kidanger2', 'scorebar-marker'

# a 44-byte WAV with no samples: osu! plays nothing (a missing file would play its default instead)
$SILENT_WAV = [byte[]](0x52, 0x49, 0x46, 0x46, 36, 0, 0, 0, 0x57, 0x41, 0x56, 0x45, 0x66, 0x6D, 0x74, 0x20, 16, 0, 0, 0, 1, 0, 1, 0,
    0x44, 0xAC, 0, 0, 0x88, 0x58, 1, 0, 2, 0, 16, 0, 0x64, 0x61, 0x74, 0x61, 0, 0, 0, 0)
$TEMPLATE_INI = '[General]', 'Name: My Skin', 'Author: ', 'Version: 2.7', 'CursorCentre: 1', '',
                '[Colours]', 'Combo1: 255,102,170', 'Combo2: 102,204,255', 'Combo3: 179,255,102', 'Combo4: 255,217,102', ''

$script:over = @{}          # element key -> @{ Files = full paths; Label = where it came from }
$script:ini = [Collections.Generic.List[string]]::new()
$script:baseDir = $null; $script:selKey = $null; $script:selKeys = [Collections.Generic.List[string]]::new(); $script:ownAp = $null; $script:insta = $null; $script:cat = 'Hitsounds'; $script:view = 'cat'; $script:genN = 0; $script:loadingIni = $false
$script:work = Join-Path $env:TEMP "osu-skin-studio\$PID"
$settingsFile = Join-Path $PSScriptRoot 'settings.txt'

# ---------- logic (no UI) ----------

function Test-Sound($key) { $soundKeys.Contains($key) }

function Get-ElementNames($key) {
    if (Test-Sound $key) { "$key.wav", "$key.ogg", "$key.mp3" } else { "$key@2x.png", "$key.png" }
}

# files for an element inside one skin folder: the first sound found, or the @2x and SD images
function Find-Element($dir, $key) {
    if (-not $dir) { return @() }
    $found = @(foreach ($n in Get-ElementNames $key) { $p = Join-Path $dir $n; if ([IO.File]::Exists($p)) { $p } })
    if (Test-Sound $key) { return @($found | Select-Object -First 1) }
    # animation (key-0.png, key-1.png, ...): osu! plays it instead of the plain image, so the frames come first
    if ([IO.File]::Exists((Join-Path $dir "$key-0.png")) -or [IO.File]::Exists((Join-Path $dir "$key-0@2x.png"))) {
        $re = "^$([regex]::Escape($key))-(\d+)(@2x)?\.png$"
        $frames = foreach ($f in [IO.Directory]::GetFiles($dir, "$key-*.png")) { if ([IO.Path]::GetFileName($f) -match $re) { [pscustomobject]@{ F = $f; N = [int]$Matches[1]; Sd = -not $Matches[2] } } }
        $found = @($frames | Sort-Object N, Sd | ForEach-Object F) + $found
    }
    $found
}

function Get-Frames($files, $key) { $re = "^$([regex]::Escape($key))-\d+(@2x)?\.png$"; foreach ($f in $files) { if ([IO.Path]::GetFileName($f) -match $re) { $f } } }

# the file that shows an element best: the one with the most in it (animations often start with blank or faint frames)
function Get-Thumb($files) {
    $files = @($files); if ($files.Count -lt 2) { return $files[0] }
    $best = $files[0]; $max = -1
    foreach ($f in $files) { $n = [Px]::Ink([IO.File]::ReadAllBytes($f)); if ($n -gt $max) { $max = $n; $best = $f } }
    $best
}

function Get-Current($key) {
    if ($script:over.ContainsKey($key)) { @($script:over[$key].Files) } else { @(Find-Element $script:baseDir $key) }
}

function Get-Ini($key) {
    foreach ($l in $script:ini) { if ($l -match "^\s*$([regex]::Escape($key))\s*:(.*)$") { return $Matches[1].Trim() } }
    ''
}

# set or remove (empty value) a key inside a section, creating the section if needed
function Get-IniColor($key, $default) {
    $p = @(((Get-Ini $key) -replace '//.*').Trim() -split '\s*,\s*')   # some skins put a // comment after the colour
    if ($p.Count -lt 3) { return $default }
    try { [Windows.Media.Color]::FromRgb([byte]$p[0], [byte]$p[1], [byte]$p[2]) } catch { $default }
}

function Set-Ini($section, $key, $value) {
    $lines = $script:ini
    $sec = -1; $end = $lines.Count
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -match '^\s*\[(.+)\]') {
            if ($sec -ge 0) { $end = $i; break }
            if ($Matches[1].Trim() -eq $section) { $sec = $i }
        }
    }
    if ($sec -lt 0) {
        if ($value -eq '') { return }
        $lines.Add(''); $lines.Add("[$section]"); $sec = $lines.Count - 1; $end = $lines.Count
    }
    $re = "^\s*$([regex]::Escape($key))\s*:"
    for ($i = $sec + 1; $i -lt $end; $i++) {
        if ($lines[$i] -match $re) {
            if ($value -eq '') { $lines.RemoveAt($i) } else { $lines[$i] = "${key}: $value" }
            return
        }
    }
    if ($value -eq '') { return }
    while ($end -gt $sec + 1 -and $lines[$end - 1].Trim() -eq '') { $end-- }   # before the section's trailing blank lines
    $lines.Insert($end, "${key}: $value")
}

function Read-Ini($dir) {
    $p = if ($dir) { Join-Path $dir 'skin.ini' }
    $lines = if ($p -and [IO.File]::Exists($p)) { [IO.File]::ReadAllLines($p) } else { $TEMPLATE_INI }
    $script:ini = [Collections.Generic.List[string]]::new([string[]]$lines)
}

function Copy-Tree($from, $to) {
    foreach ($d in [IO.Directory]::GetDirectories($from, '*', 'AllDirectories')) { [void][IO.Directory]::CreateDirectory($to + $d.Substring($from.Length)) }
    foreach ($f in [IO.Directory]::GetFiles($from, '*', 'AllDirectories')) { [IO.File]::Copy($f, $to + $f.Substring($from.Length), $true) }
}

# writes base + changes + skin.ini into $target (or changes $target itself with -InPlace)
function Build-Skin($target, [switch]$InPlace) {
    [void][IO.Directory]::CreateDirectory($target)
    if (-not $InPlace -and $script:baseDir) { Copy-Tree $script:baseDir $target }
    foreach ($k in @($script:over.Keys)) {
        $o = $script:over[$k]
        if ($InPlace -and @($o.Files | Where-Object { [IO.Path]::GetDirectoryName($_) -eq $target }).Count) { continue }
        foreach ($n in Get-ElementNames $k) { $p = Join-Path $target $n; if ([IO.File]::Exists($p)) { [IO.File]::Delete($p) } }
        if (-not (Test-Sound $k)) {
            # animated frames (hit300-0.png ...) would win over the new image, so remove them
            foreach ($f in [IO.Directory]::GetFiles($target, "$k-*.png")) {
                if ([IO.Path]::GetFileName($f) -match "^$([regex]::Escape($k))-\d+(@2x)?\.png$") { [IO.File]::Delete($f) }
            }
        }
        foreach ($f in $o.Files) { [IO.File]::Copy($f, (Join-Path $target ([IO.Path]::GetFileName($f))), $true) }
    }
    [IO.File]::WriteAllLines((Join-Path $target 'skin.ini'), [string[]]$script:ini, [Text.UTF8Encoding]::new($false))
}

function New-WorkDir { $script:genN++; $d = Join-Path $script:work $script:genN; [void][IO.Directory]::CreateDirectory($d); $d }

function Save-Png($bmp, $path) {
    $enc = [Windows.Media.Imaging.PngBitmapEncoder]::new()
    $enc.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bmp))
    $fs = [IO.File]::Create($path); try { $enc.Save($fs) } finally { $fs.Dispose() }
}

# saves key@2x.png and a half-size key.png; returns both paths
function Save-Pair($bmp, $key) {
    $dir = New-WorkDir
    $hd = Join-Path $dir "$key@2x.png"; Save-Png $bmp $hd
    $sd = Join-Path $dir "$key.png"
    Save-Png ([Windows.Media.Imaging.TransformedBitmap]::new($bmp, [Windows.Media.ScaleTransform]::new(0.5, 0.5))) $sd
    @($hd, $sd)
}

# loads through a stream: no file lock, and paths with # or [ ] work
function Read-Bitmap($path, [int]$decodeWidth = 0) {
    $img = [Windows.Media.Imaging.BitmapImage]::new()
    $img.BeginInit()
    $img.StreamSource = [IO.MemoryStream]::new([IO.File]::ReadAllBytes($path))
    $img.CacheOption = 'OnLoad'
    if ($decodeWidth) { $img.DecodePixelWidth = $decodeWidth }
    $img.EndInit(); $img.Freeze(); $img
}

# odd local names on purpose: $draw runs in this scope and must see the caller's variables ($w, $c, ...), not ours
function New-Canvas([int]$__cw, [int]$__ch, [scriptblock]$__draw) {
    $__dv = [Windows.Media.DrawingVisual]::new()
    $__dc = $__dv.RenderOpen(); & $__draw $__dc; $__dc.Close()
    $__rt = [Windows.Media.Imaging.RenderTargetBitmap]::new($__cw, $__ch, 96, 96, [Windows.Media.PixelFormats]::Pbgra32)
    $__rt.Render($__dv); $__rt.Freeze(); $__rt
}

# files that make an element show or play nothing in game: a blank image pair or a silent wav
function New-EmptyElement($key) {
    if (Test-Sound $key) { $p = Join-Path (New-WorkDir) "$key.wav"; [IO.File]::WriteAllBytes($p, $SILENT_WAV); return @($p) }
    Save-Pair (New-Canvas 2 2 { param($dc) }) $key
}

function New-Brush($color) { [Windows.Media.SolidColorBrush]::new($color) }
function New-Argb($a, $c) { [Windows.Media.Color]::FromArgb($a, $c.R, $c.G, $c.B) }

function New-Glyph($text, $font, $em, $fill, $outline) {
    $ft = [Windows.Media.FormattedText]::new($text, [Globalization.CultureInfo]::InvariantCulture, 'LeftToRight',
        [Windows.Media.Typeface]::new($font), $em, [Windows.Media.Brushes]::White)
    $pad = [math]::Ceiling($em * 0.08)
    $geo = $ft.BuildGeometry([Windows.Point]::new($pad, $pad))
    $w = [int][math]::Ceiling($ft.WidthIncludingTrailingWhitespace + 2 * $pad)
    $h = [int][math]::Ceiling($ft.Height + 2 * $pad)
    New-Canvas $w $h { param($dc) $dc.DrawGeometry((New-Brush $fill), [Windows.Media.Pen]::new((New-Brush $outline), $em * 0.06), $geo) }
}

# ---------- AI theme (logic) ----------

$AI_SYSTEM = @'
You design colour themes for osu! skins. Reply with only a JSON object and no other text:
{"name": "short skin name", "combo": ["#RRGGBB", "#RRGGBB", "#RRGGBB", "#RRGGBB"],
 "cursor_fill": "#RRGGBB", "cursor_border": "#RRGGBB", "circle_ring": "#RRGGBB", "approach": "#RRGGBB",
 "number_fill": "#RRGGBB", "number_outline": "#RRGGBB", "slider_border": "#RRGGBB",
 "sounds_from": "exact name of one installed skin whose hitsounds likely fit the theme, or empty"}
Combo colours are tinted onto white hit circles: keep them vivid and clearly different from each other.
Numbers are drawn on top of the circles, so they must stay readable on every combo colour.
'@

# model reply -> validated theme; any colour that is missing or malformed is left out so the current one stays
function ConvertFrom-AiTheme($text) {
    $text = $text -replace '(?s)<think>.*?</think>', ''          # local reasoning models print their thoughts first
    $json = [regex]::Match($text, '(?s)\{.*\}').Value
    if (-not $json) { throw "The model didn't reply with a theme. Try again or pick another model." }
    $t = $json | ConvertFrom-Json
    $hex = '^#[0-9A-Fa-f]{6}$'
    $combo = @(@($t.combo) | Where-Object { "$_" -match $hex } | Select-Object -First 8)
    if ($combo.Count -lt 2) { throw 'The model sent fewer than 2 usable combo colours. Try again.' }
    $name = ("$($t.name)" -replace '[^\w \-()!.]', '').Trim()
    $out = @{ Name = $name.Substring(0, [math]::Min(40.0, $name.Length)); Combo = $combo; SoundsFrom = "$($t.sounds_from)".Trim() }
    foreach ($k in 'cursor_fill', 'cursor_border', 'circle_ring', 'approach', 'number_fill', 'number_outline', 'slider_border') {
        $out[$k] = if ("$($t.$k)" -match $hex) { "$($t.$k)".ToUpper() } else { $null }
    }
    $out
}

function ConvertTo-Rgb($hex) { $c = [Windows.Media.ColorConverter]::ConvertFromString($hex); "$($c.R),$($c.G),$($c.B)" }

if ($SelfTest) {
    function Assert($cond, $what) { if (-not $cond) { throw "FAIL: $what" } }
    $a = ConvertFrom-AiTheme "<think>hmm {not this}</think>Sure! {`"name`": `"Deep/Sea`", `"combo`": [`"#00ccff`", `"bad`", `"#112233`"], `"cursor_fill`": `"#ff0000`", `"approach`": 5}"
    Assert ($a.Combo.Count -eq 2 -and $a.Name -eq 'DeepSea') 'AI reply: think tags, invalid colours, unsafe name chars'
    Assert ($a.cursor_fill -eq '#FF0000' -and $null -eq $a.approach) 'AI reply: colours validated'
    Assert ((ConvertTo-Rgb '#00CCFF') -eq '0,204,255') 'hex to skin.ini colour'
    $bad = $false; try { ConvertFrom-AiTheme 'no json here' } catch { $bad = $true }; Assert $bad 'AI reply without JSON rejected'
    $script:ini = [Collections.Generic.List[string]]::new([string[]]@('[General]', 'Name: A', '', '[Colours]', 'Combo1: 1,2,3', ''))
    Set-Ini 'General' 'Author' 'me'; Set-Ini 'Colours' 'Combo1' '9,9,9'; Set-Ini 'Colours' 'Combo2' '4,5,6'
    Set-Ini 'Fonts' 'HitCirclePrefix' 'default'; Set-Ini 'General' 'Name' ''; Set-Ini 'General' 'Nope' ''
    Assert (@($CATALOG.Values | ForEach-Object { $_ } | Where-Object { $_ -isnot [string] }).Count -eq 0) 'catalog is flat'
    Assert ($soundKeys.Contains('menu-play-hover') -and $soundKeys.Contains('taiko-drum-hitfinish') -and $soundKeys.Contains('drum-sliderwhistle')) 'all osu! sounds listed'
    Assert ($soundKeys.Count -eq 106) "sound count ($($soundKeys.Count))"
    Assert ((Get-Ini 'Author') -eq 'me') 'add key'
    Assert ((Get-Ini 'Combo1') -eq '9,9,9') 'replace key'
    Assert ((Get-Ini 'Combo2') -eq '4,5,6') 'add key to second section'
    Set-Ini 'Colours' 'Combo3' '206, 188, 178 // #CEBCB2'; Assert ((Get-IniColor 'Combo3' $null).B -eq 178) 'colour with a comment'
    Assert ((Get-Ini 'Name') -eq '') 'remove key'
    Assert ($script:ini.IndexOf('Author: me') -lt $script:ini.IndexOf('[Colours]')) 'key stays in its section'
    Assert ($script:ini.Contains('[Fonts]')) 'new section'

    $t = Join-Path $env:TEMP "skin-studio-test-$PID"; $base = Join-Path $t 'base [x] #1'; $out = Join-Path $t 'out'
    [void][IO.Directory]::CreateDirectory($base)
    'snd' | Set-Content -LiteralPath (Join-Path $base 'normal-hitclap.ogg')
    foreach ($n in 'cursor.png', 'cursor@2x.png', 'hit300-0.png', 'hit300-1.png') { 'img' | Set-Content -LiteralPath (Join-Path $base $n) }
    Assert (@(Find-Element $base 'normal-hitclap')[0] -like '*.ogg') 'find sound'
    Assert (@(Find-Element $base 'cursor').Count -eq 2) 'find @2x and SD image'
    Assert (@(Find-Element $base 'hit0').Count -eq 0) 'missing element'
    Assert ((@(Find-Element $base 'hit300') | ForEach-Object { [IO.Path]::GetFileName($_) }) -join ',' -eq 'hit300-0.png,hit300-1.png') 'animation frames found in order'

    $script:baseDir = $base; $script:work = Join-Path $t 'work'
    $script:over['cursor'] = @{ Files = (Save-Pair (New-Canvas 64 64 { param($dc) }) 'cursor'); Label = 'test' }
    $script:over['hit300'] = @{ Files = (Save-Pair (New-Canvas 64 64 { param($dc) }) 'hit300'); Label = 'test' }
    'snd' | Set-Content -LiteralPath (Join-Path $base 'drum-hitclap.ogg')
    $script:over['drum-hitclap'] = @{ Files = (New-EmptyElement 'drum-hitclap'); Label = 'test' }
    $script:over['scorebar-bg'] = @{ Files = (New-EmptyElement 'scorebar-bg'); Label = 'test' }
    Build-Skin $out
    Assert ((Get-Item -LiteralPath (Join-Path $out 'cursor@2x.png')).Length -gt 10) 'override replaces file'
    Assert ((Get-Item -LiteralPath (Join-Path $out 'drum-hitclap.wav')).Length -eq 44 -and -not [IO.File]::Exists((Join-Path $out 'drum-hitclap.ogg'))) 'empty sound replaces the ogg'
    Assert ((Read-Bitmap (Join-Path $out 'scorebar-bg@2x.png')).PixelWidth -eq 2 -and [IO.File]::Exists((Join-Path $out 'scorebar-bg.png'))) 'empty image pair'
    Assert ([IO.File]::Exists((Join-Path $out 'normal-hitclap.ogg'))) 'base files copied'
    Assert (-not [IO.File]::Exists((Join-Path $out 'hit300-0.png'))) 'animated frames removed'
    Assert ((Get-Content -LiteralPath (Join-Path $out 'skin.ini')) -contains 'Author: me') 'skin.ini written'
    $px = [byte[]](200, 100, 50, 128); [Px]::Mul($px, 255, 255, 255); Assert (($px -join ',') -eq '200,100,50,128') 'white combo colour changes nothing'
    [Px]::Mul($px, 0, 255, 51); Assert (($px -join ',') -eq '40,100,0,128') 'combo colour multiplies'
    $g = New-Glyph '7' 'Segoe UI Black' 64 ([Windows.Media.Colors]::White) ([Windows.Media.Colors]::Black)
    Assert ($g.PixelWidth -gt 20 -and $g.PixelHeight -gt 40) 'number glyph renders'
    Remove-Item -LiteralPath $t -Recurse -Force
    'SELFTEST OK'
    return
}

# ---------- UI ----------

$brushConv = [Windows.Media.BrushConverter]::new()
function B($hex) { $brushConv.ConvertFromString($hex) }

$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
  Title="osu! skin studio" Width="1280" Height="820" MinWidth="1060" MinHeight="600" WindowStartupLocation="CenterScreen"
  Background="#17141C" Foreground="#F2EEF6" FontFamily="Segoe UI Variable Text, Segoe UI" FontSize="13" UseLayoutRounding="True"
  TextOptions.TextFormattingMode="Display">
 <Window.Resources>
  <FontFamily x:Key="IconFont">Segoe Fluent Icons, Segoe MDL2 Assets</FontFamily>
  <Style x:Key="Icon" TargetType="TextBlock">
   <Setter Property="FontFamily" Value="{StaticResource IconFont}"/><Setter Property="FontSize" Value="14"/>
   <Setter Property="VerticalAlignment" Value="Center"/><Setter Property="Margin" Value="0,0,8,0"/>
  </Style>

  <!-- buttons: pink = main action, Ghost = everything else -->
  <Style TargetType="Button">
   <Setter Property="Background" Value="#FF66AB"/><Setter Property="Foreground" Value="White"/>
   <Setter Property="Padding" Value="16,8"/><Setter Property="Cursor" Value="Hand"/><Setter Property="FontWeight" Value="SemiBold"/>
   <Setter Property="Template"><Setter.Value>
    <ControlTemplate TargetType="Button">
     <Border x:Name="b" Background="{TemplateBinding Background}" CornerRadius="8">
      <Grid>
       <Border x:Name="hl" Background="White" Opacity="0" CornerRadius="8"/>
       <ContentPresenter Margin="{TemplateBinding Padding}" HorizontalAlignment="Center" VerticalAlignment="Center"/>
      </Grid>
     </Border>
     <ControlTemplate.Triggers>
      <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="hl" Property="Opacity" Value="0.1"/></Trigger>
      <Trigger Property="IsPressed" Value="True"><Setter TargetName="hl" Property="Opacity" Value="0.2"/></Trigger>
      <Trigger Property="IsEnabled" Value="False"><Setter TargetName="b" Property="Opacity" Value="0.4"/></Trigger>
     </ControlTemplate.Triggers>
    </ControlTemplate>
   </Setter.Value></Setter>
  </Style>
  <Style x:Key="Ghost" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}">
   <Setter Property="Background" Value="#342C3E"/><Setter Property="Foreground" Value="#E6E0EC"/>
  </Style>
  <!-- bin button in the skin list: shows on the skin under the mouse and on the selected one -->
  <Style x:Key="SkinBin" TargetType="Button" BasedOn="{StaticResource Ghost}">
   <Setter Property="Background" Value="Transparent"/><Setter Property="Foreground" Value="#FF8A9B"/><Setter Property="Padding" Value="6,2"/>
   <Setter Property="FontFamily" Value="{StaticResource IconFont}"/><Setter Property="FontWeight" Value="Normal"/><Setter Property="FontSize" Value="13"/><Setter Property="Opacity" Value="0"/>
   <Style.Triggers>
    <DataTrigger Binding="{Binding IsMouseOver, RelativeSource={RelativeSource AncestorType=RadioButton}}" Value="True"><Setter Property="Opacity" Value="1"/></DataTrigger>
    <DataTrigger Binding="{Binding IsChecked, RelativeSource={RelativeSource AncestorType=RadioButton}}" Value="True"><Setter Property="Opacity" Value="1"/></DataTrigger>
    <Trigger Property="IsKeyboardFocused" Value="True"><Setter Property="Opacity" Value="1"/></Trigger>
   </Style.Triggers>
  </Style>
  <Style x:Key="Round" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}">
   <Setter Property="Background" Value="#342C3E"/><Setter Property="Padding" Value="0"/>
   <Setter Property="FontFamily" Value="{StaticResource IconFont}"/><Setter Property="FontSize" Value="14"/>
   <Setter Property="Template"><Setter.Value>
    <ControlTemplate TargetType="Button">
     <Grid>
      <Ellipse x:Name="e" Fill="{TemplateBinding Background}"/>
      <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center" Margin="2,0,0,0"/>
     </Grid>
     <ControlTemplate.Triggers>
      <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="e" Property="Fill" Value="#FF66AB"/></Trigger>
      <Trigger Property="IsEnabled" Value="False"><Setter TargetName="e" Property="Opacity" Value="0.35"/></Trigger>
     </ControlTemplate.Triggers>
    </ControlTemplate>
   </Setter.Value></Setter>
  </Style>

  <!-- pills: categories and other one-of-many choices -->
  <Style TargetType="ToggleButton">
   <Setter Property="Foreground" Value="#CFC8D8"/><Setter Property="Cursor" Value="Hand"/><Setter Property="Margin" Value="0,0,6,8"/>
   <Setter Property="Template"><Setter.Value>
    <ControlTemplate TargetType="ToggleButton">
     <Border x:Name="b" Background="#26212E" BorderBrush="#342C3E" BorderThickness="1" CornerRadius="15" Padding="14,6"><ContentPresenter/></Border>
     <ControlTemplate.Triggers>
      <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#312A3A"/></Trigger>
      <Trigger Property="IsChecked" Value="True">
       <Setter TargetName="b" Property="Background" Value="#FF66AB"/><Setter TargetName="b" Property="BorderBrush" Value="#FF66AB"/>
       <Setter Property="Foreground" Value="White"/>
      </Trigger>
     </ControlTemplate.Triggers>
    </ControlTemplate>
   </Setter.Value></Setter>
  </Style>
  <Style TargetType="RadioButton" BasedOn="{StaticResource {x:Type ToggleButton}}"/>

  <!-- top tabs: text with a pink underline -->
  <Style x:Key="Tab" TargetType="RadioButton">
   <Setter Property="Foreground" Value="#A79FB3"/><Setter Property="Cursor" Value="Hand"/><Setter Property="FontSize" Value="14"/><Setter Property="FontWeight" Value="SemiBold"/>
   <Setter Property="Template"><Setter.Value>
    <ControlTemplate TargetType="RadioButton">
     <Grid Background="Transparent" Margin="0,0,26,0">
      <ContentPresenter Margin="2,8,2,12"/>
      <Border x:Name="bar" Height="3" CornerRadius="2" Background="#FF66AB" VerticalAlignment="Bottom" Opacity="0"/>
     </Grid>
     <ControlTemplate.Triggers>
      <Trigger Property="IsMouseOver" Value="True"><Setter Property="Foreground" Value="#F2EEF6"/></Trigger>
      <Trigger Property="IsChecked" Value="True"><Setter TargetName="bar" Property="Opacity" Value="1"/><Setter Property="Foreground" Value="White"/></Trigger>
     </ControlTemplate.Triggers>
    </ControlTemplate>
   </Setter.Value></Setter>
  </Style>

  <!-- left list: selected skin gets a tinted row and a pink bar -->
  <Style x:Key="SkinItem" TargetType="RadioButton">
   <Setter Property="Foreground" Value="#CFC8D8"/><Setter Property="Cursor" Value="Hand"/><Setter Property="Margin" Value="0,0,0,2"/>
   <Setter Property="Template"><Setter.Value>
    <ControlTemplate TargetType="RadioButton">
     <Grid Background="Transparent">
      <Border x:Name="b" Background="Transparent" CornerRadius="8" Padding="14,7"><ContentPresenter/></Border>
      <Border x:Name="bar" Width="3" CornerRadius="2" HorizontalAlignment="Left" Margin="0,7" Background="#FF66AB" Opacity="0"/>
     </Grid>
     <ControlTemplate.Triggers>
      <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#2A2431"/></Trigger>
      <Trigger Property="IsChecked" Value="True">
       <Setter TargetName="b" Property="Background" Value="#3A2740"/><Setter TargetName="bar" Property="Opacity" Value="1"/>
       <Setter Property="Foreground" Value="White"/>
      </Trigger>
     </ControlTemplate.Triggers>
    </ControlTemplate>
   </Setter.Value></Setter>
  </Style>

  <!-- inputs: rounded, pink focus ring, Tag = placeholder -->
  <Style TargetType="TextBox">
   <Setter Property="Background" Value="#1C1822"/><Setter Property="Foreground" Value="#F2EEF6"/><Setter Property="BorderBrush" Value="#3A3245"/>
   <Setter Property="BorderThickness" Value="1"/><Setter Property="Padding" Value="8,6"/><Setter Property="CaretBrush" Value="White"/>
   <Setter Property="SelectionBrush" Value="#FF66AB"/><Setter Property="VerticalContentAlignment" Value="Center"/>
   <Setter Property="Template"><Setter.Value>
    <ControlTemplate TargetType="TextBox">
     <Border x:Name="b" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="8">
      <Grid Margin="{TemplateBinding Padding}">
       <TextBlock x:Name="ph" Text="{Binding Tag, RelativeSource={RelativeSource TemplatedParent}}" Foreground="#6F6780" Margin="3,0,0,0"
                  VerticalAlignment="Center" Visibility="Collapsed" IsHitTestVisible="False"/>
       <ScrollViewer x:Name="PART_ContentHost" VerticalAlignment="Center"/>
      </Grid>
     </Border>
     <ControlTemplate.Triggers>
      <Trigger Property="Text" Value=""><Setter TargetName="ph" Property="Visibility" Value="Visible"/></Trigger>
      <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="BorderBrush" Value="#54496B"/></Trigger>
      <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="b" Property="BorderBrush" Value="#FF66AB"/></Trigger>
     </ControlTemplate.Triggers>
    </ControlTemplate>
   </Setter.Value></Setter>
  </Style>
  <Style TargetType="PasswordBox">
   <Setter Property="Background" Value="#1C1822"/><Setter Property="Foreground" Value="#F2EEF6"/><Setter Property="BorderBrush" Value="#3A3245"/>
   <Setter Property="BorderThickness" Value="1"/><Setter Property="Padding" Value="8,6"/><Setter Property="CaretBrush" Value="White"/>
   <Setter Property="SelectionBrush" Value="#FF66AB"/>
   <Setter Property="Template"><Setter.Value>
    <ControlTemplate TargetType="PasswordBox">
     <Border x:Name="b" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="8">
      <ScrollViewer x:Name="PART_ContentHost" Margin="{TemplateBinding Padding}" VerticalAlignment="Center"/>
     </Border>
     <ControlTemplate.Triggers>
      <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="b" Property="BorderBrush" Value="#FF66AB"/></Trigger>
     </ControlTemplate.Triggers>
    </ControlTemplate>
   </Setter.Value></Setter>
  </Style>

  <Style TargetType="CheckBox">
   <Setter Property="Foreground" Value="#CFC8D8"/><Setter Property="Margin" Value="0,8,0,0"/><Setter Property="Cursor" Value="Hand"/>
   <Setter Property="Template"><Setter.Value>
    <ControlTemplate TargetType="CheckBox">
     <StackPanel Orientation="Horizontal" Background="Transparent">
      <Border x:Name="box" Width="18" Height="18" CornerRadius="5" BorderThickness="2" BorderBrush="#5A4E68" VerticalAlignment="Center">
       <Path x:Name="mark" Data="M2.5,7 L5.5,10 L11.5,3.5" Stroke="White" StrokeThickness="2.2" Visibility="Collapsed"
             StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round"/>
      </Border>
      <ContentPresenter Margin="10,0,0,0" VerticalAlignment="Center"/>
     </StackPanel>
     <ControlTemplate.Triggers>
      <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="box" Property="BorderBrush" Value="#FF85BC"/></Trigger>
      <Trigger Property="IsChecked" Value="True">
       <Setter TargetName="box" Property="Background" Value="#FF66AB"/><Setter TargetName="box" Property="BorderBrush" Value="#FF66AB"/>
       <Setter TargetName="mark" Property="Visibility" Value="Visible"/>
      </Trigger>
     </ControlTemplate.Triggers>
    </ControlTemplate>
   </Setter.Value></Setter>
  </Style>

  <!-- slider: pink fill with a white ball, like a slider ball -->
  <Style x:Key="SliderFill" TargetType="RepeatButton">
   <Setter Property="Focusable" Value="False"/>
   <Setter Property="Template"><Setter.Value>
    <ControlTemplate TargetType="RepeatButton"><Grid Background="Transparent"><Border Height="4" CornerRadius="2" Background="#FF66AB"/></Grid></ControlTemplate>
   </Setter.Value></Setter>
  </Style>
  <Style x:Key="SliderRest" TargetType="RepeatButton">
   <Setter Property="Focusable" Value="False"/>
   <Setter Property="Template"><Setter.Value>
    <ControlTemplate TargetType="RepeatButton"><Grid Background="Transparent"><Border Height="4" CornerRadius="2" Background="#3A3245"/></Grid></ControlTemplate>
   </Setter.Value></Setter>
  </Style>
  <Style TargetType="Slider">
   <Setter Property="Cursor" Value="Hand"/><Setter Property="VerticalAlignment" Value="Center"/>
   <Setter Property="Template"><Setter.Value>
    <ControlTemplate TargetType="Slider">
     <Track x:Name="PART_Track" Height="22">
      <Track.DecreaseRepeatButton><RepeatButton Command="Slider.DecreaseLarge" Style="{StaticResource SliderFill}"/></Track.DecreaseRepeatButton>
      <Track.IncreaseRepeatButton><RepeatButton Command="Slider.IncreaseLarge" Style="{StaticResource SliderRest}"/></Track.IncreaseRepeatButton>
      <Track.Thumb>
       <Thumb>
        <Thumb.Template><ControlTemplate TargetType="Thumb"><Ellipse Width="16" Height="16" Fill="White" Stroke="#FF66AB" StrokeThickness="3"/></ControlTemplate></Thumb.Template>
       </Thumb>
      </Track.Thumb>
     </Track>
    </ControlTemplate>
   </Setter.Value></Setter>
  </Style>

  <!-- thin dark scrollbars -->
  <Style TargetType="ScrollBar">
   <Setter Property="Width" Value="10"/><Setter Property="MinWidth" Value="10"/>
   <Setter Property="Template"><Setter.Value>
    <ControlTemplate TargetType="ScrollBar">
     <Track x:Name="PART_Track" IsDirectionReversed="True">
      <Track.Thumb>
       <Thumb>
        <Thumb.Template>
         <ControlTemplate TargetType="Thumb">
          <Border x:Name="t" Background="#3E3549" CornerRadius="4" Margin="2"/>
          <ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter TargetName="t" Property="Background" Value="#5E5070"/></Trigger></ControlTemplate.Triggers>
         </ControlTemplate>
        </Thumb.Template>
       </Thumb>
      </Track.Thumb>
     </Track>
    </ControlTemplate>
   </Setter.Value></Setter>
   <Style.Triggers>
    <Trigger Property="Orientation" Value="Horizontal">
     <Setter Property="Width" Value="Auto"/><Setter Property="MinWidth" Value="0"/><Setter Property="Height" Value="10"/>
     <Setter Property="Template"><Setter.Value>
      <ControlTemplate TargetType="ScrollBar">
       <Track x:Name="PART_Track"><Track.Thumb><Thumb><Thumb.Template><ControlTemplate TargetType="Thumb"><Border Background="#3E3549" CornerRadius="4" Margin="2"/></ControlTemplate></Thumb.Template></Thumb></Track.Thumb></Track>
      </ControlTemplate>
     </Setter.Value></Setter>
    </Trigger>
   </Style.Triggers>
  </Style>

  <Style TargetType="ToolTip">
   <Setter Property="Foreground" Value="#F2EEF6"/>
   <Setter Property="Template"><Setter.Value>
    <ControlTemplate TargetType="ToolTip">
     <Border Background="#2D2636" BorderBrush="#463C52" BorderThickness="1" CornerRadius="6" Padding="9,6" MaxWidth="340">
      <ContentPresenter><ContentPresenter.Resources><Style TargetType="TextBlock"><Setter Property="TextWrapping" Value="Wrap"/></Style></ContentPresenter.Resources></ContentPresenter>
     </Border>
    </ControlTemplate>
   </Setter.Value></Setter>
  </Style>

  <Style TargetType="ListBox">
   <Setter Property="Background" Value="#1C1822"/><Setter Property="BorderBrush" Value="#3A3245"/><Setter Property="Foreground" Value="#E6E0EC"/>
   <Setter Property="Padding" Value="4"/><Setter Property="MaxHeight" Value="150"/>
  </Style>
  <Style TargetType="ListBoxItem">
   <Setter Property="Cursor" Value="Hand"/>
   <Setter Property="Template"><Setter.Value>
    <ControlTemplate TargetType="ListBoxItem">
     <Border x:Name="b" Background="Transparent" CornerRadius="6" Padding="8,5"><ContentPresenter/></Border>
     <ControlTemplate.Triggers>
      <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#312A3A"/></Trigger>
      <Trigger Property="IsSelected" Value="True"><Setter TargetName="b" Property="Background" Value="#FF66AB"/></Trigger>
     </ControlTemplate.Triggers>
    </ControlTemplate>
   </Setter.Value></Setter>
  </Style>

  <Style x:Key="Label" TargetType="TextBlock">
   <Setter Property="Foreground" Value="#7E7590"/><Setter Property="FontSize" Value="11"/><Setter Property="FontWeight" Value="Bold"/><Setter Property="Margin" Value="2,0,0,8"/>
  </Style>
  <Style x:Key="Panel" TargetType="Border">
   <Setter Property="Background" Value="#1F1B26"/><Setter Property="CornerRadius" Value="12"/><Setter Property="Padding" Value="14"/>
  </Style>
  <Style x:Key="Card" TargetType="Border">
   <Setter Property="Background" Value="#231E2A"/><Setter Property="BorderBrush" Value="#2F2838"/><Setter Property="BorderThickness" Value="1"/>
   <Setter Property="CornerRadius" Value="12"/><Setter Property="Padding" Value="16"/><Setter Property="Margin" Value="0,0,12,12"/><Setter Property="Width" Value="290"/>
  </Style>
  <Style x:Key="CardTitle" TargetType="TextBlock"><Setter Property="FontSize" Value="15"/><Setter Property="FontWeight" Value="SemiBold"/></Style>
  <Style x:Key="Hint" TargetType="TextBlock"><Setter Property="Foreground" Value="#A79FB3"/><Setter Property="TextWrapping" Value="Wrap"/><Setter Property="Margin" Value="0,4,0,0"/></Style>
  <Style x:Key="Tile" TargetType="Border">
   <Setter Property="Background" Value="#231E2A"/><Setter Property="CornerRadius" Value="10"/><Setter Property="Cursor" Value="Hand"/>
   <Style.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter Property="Background" Value="#2C2635"/></Trigger></Style.Triggers>
  </Style>
  <Style x:Key="Swatch" TargetType="Border">
   <Setter Property="Width" Value="40"/><Setter Property="Height" Value="26"/><Setter Property="CornerRadius" Value="6"/>
   <Setter Property="BorderBrush" Value="#55FFFFFF"/><Setter Property="BorderThickness" Value="1"/><Setter Property="Cursor" Value="Hand"/>
   <Setter Property="Margin" Value="0,0,14,0"/><Setter Property="ToolTip" Value="Click to pick a colour"/>
  </Style>
  <Style x:Key="FieldLabel" TargetType="TextBlock">
   <Setter Property="Width" Value="64"/><Setter Property="Foreground" Value="#A79FB3"/><Setter Property="VerticalAlignment" Value="Center"/>
  </Style>
 </Window.Resources>

 <Grid Margin="18,10,18,16">
  <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="*"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>

  <!-- header: logo, tabs, how-to steps -->
  <DockPanel>
   <StackPanel Orientation="Horizontal" VerticalAlignment="Center" Margin="0,0,36,0">
    <Button x:Name="SideBtn" Style="{StaticResource Round}" Width="30" Height="30" Margin="0,0,12,0" Content="&#xE700;" FontSize="13" ToolTip="Hide / show the skin list (Ctrl+B)"/>
    <Grid Width="30" Height="30" Margin="0,0,10,0">
     <Ellipse Fill="#FF66AB"/><Ellipse Margin="5" Stroke="White" StrokeThickness="2.5"/>
    </Grid>
    <TextBlock VerticalAlignment="Center" FontSize="19"><Run Text="osu!" FontWeight="Bold"/><Run Text=" skin studio" Foreground="#CFC8D8"/></TextBlock>
   </StackPanel>
   <Button x:Name="BrowserBtn" DockPanel.Dock="Right" Style="{StaticResource Ghost}" Padding="12,7" Margin="8,0,0,0" VerticalAlignment="Center"
           ToolTip="Our other free app: search and download beatmaps straight into osu! (opens its GitHub page)">
    <StackPanel Orientation="Horizontal"><TextBlock Style="{StaticResource Icon}" Text="&#xE8A7;" FontSize="13"/><TextBlock Text="Check out Beatmap Browser"/></StackPanel>
   </Button>
   <Button x:Name="ModuleBtn" DockPanel.Dock="Right" Style="{StaticResource Ghost}" Padding="12,7" Margin="18,0,0,0" VerticalAlignment="Center"
           ToolTip="Step-by-step guide: sizes and how to make every skin part from scratch (opens in your browser)">
    <StackPanel Orientation="Horizontal"><TextBlock Style="{StaticResource Icon}" Text="&#xE82D;" FontSize="13"/><TextBlock Text="Module"/></StackPanel>
   </Button>
   <StackPanel x:Name="TabPanel" Orientation="Horizontal" VerticalAlignment="Center">
    <RadioButton Style="{StaticResource Tab}" GroupName="tab" Tag="ElementsPanel" IsChecked="True" AutomationProperties.Name="Elements">
     <StackPanel Orientation="Horizontal"><TextBlock Style="{StaticResource Icon}" Text="&#xE8A9;"/><TextBlock Text="Elements"/></StackPanel>
    </RadioButton>
    <RadioButton Style="{StaticResource Tab}" GroupName="tab" Tag="DesignPanel" AutomationProperties.Name="Designer">
     <StackPanel Orientation="Horizontal"><TextBlock Style="{StaticResource Icon}" Text="&#xE790;"/><TextBlock Text="Designer"/></StackPanel>
    </RadioButton>
    <RadioButton Style="{StaticResource Tab}" GroupName="tab" Tag="IniPanel" AutomationProperties.Name="skin.ini">
     <StackPanel Orientation="Horizontal"><TextBlock Style="{StaticResource Icon}" Text="&#xE713;"/><TextBlock Text="skin.ini"/></StackPanel>
    </RadioButton>
   </StackPanel>
   <TextBlock HorizontalAlignment="Right" VerticalAlignment="Center" TextTrimming="CharacterEllipsis" Foreground="#7E7590" FontSize="12">
    <Run Text="1" Foreground="#FF66AB" FontWeight="Bold"/><Run Text=" Pick a base   "/>
    <Run Text="2" Foreground="#FF66AB" FontWeight="Bold"/><Run Text=" Swap or create parts   "/>
    <Run Text="3" Foreground="#FF66AB" FontWeight="Bold"/><Run Text=" Save"/>
   </TextBlock>
  </DockPanel>

  <Grid Grid.Row="1" Margin="0,12,0,0">
   <Grid.ColumnDefinitions>
    <ColumnDefinition x:Name="LeftCol" Width="250" MinWidth="180" MaxWidth="560"/><ColumnDefinition x:Name="LeftGap" Width="14"/><ColumnDefinition MinWidth="300"/><ColumnDefinition Width="14"/><ColumnDefinition x:Name="RightCol" Width="330" MinWidth="300" MaxWidth="720"/>
   </Grid.ColumnDefinitions>

   <!-- left: base skin (drag the gap to resize, Ctrl+B or the menu button to hide) -->
   <GridSplitter x:Name="LeftSplit" Grid.Column="1" Width="14" HorizontalAlignment="Stretch" ResizeBehavior="PreviousAndNext" Cursor="SizeWE" Background="Transparent"
                 ToolTip="Drag to resize the skin list">
    <GridSplitter.Template><ControlTemplate TargetType="GridSplitter"><Border Background="Transparent"><Border Width="3" Height="40" CornerRadius="2" Background="#3A3245"/></Border></ControlTemplate></GridSplitter.Template>
   </GridSplitter>
   <Border x:Name="LeftPanel" Style="{StaticResource Panel}" Padding="10,14">
    <DockPanel>
     <StackPanel DockPanel.Dock="Top">
      <TextBlock Text="START FRESH" Style="{StaticResource Label}" Margin="6,0,0,6"/>
      <StackPanel x:Name="StartList" Margin="0,0,0,12"/>
      <DockPanel Margin="0,0,2,6">
       <Button x:Name="SkinsDirBtn" DockPanel.Dock="Right" Style="{StaticResource Ghost}" Padding="8,3" FontSize="11">
        <StackPanel Orientation="Horizontal"><TextBlock Style="{StaticResource Icon}" Text="&#xE8B7;" FontSize="11"/><TextBlock Text="Folder"/></StackPanel>
       </Button>
       <TextBlock x:Name="SkinCount" Text="YOUR SKINS" Style="{StaticResource Label}" Margin="6,0,0,0" VerticalAlignment="Center"/>
      </DockPanel>
      <Grid Margin="2,0,2,8">
       <TextBox x:Name="SkinSearch" Tag="Search skins" Padding="30,6,8,6"/>
       <TextBlock Style="{StaticResource Icon}" Text="&#xE721;" Foreground="#7E7590" FontSize="12" Margin="11,0,0,0" HorizontalAlignment="Left" IsHitTestVisible="False"/>
      </Grid>
     </StackPanel>
     <ScrollViewer VerticalScrollBarVisibility="Auto" FlowDirection="RightToLeft"><StackPanel x:Name="SkinList" FlowDirection="LeftToRight" Margin="4,0,0,0"/></ScrollViewer>
    </DockPanel>
   </Border>

   <!-- middle: tab content -->
   <Grid Grid.Column="2">
    <DockPanel x:Name="ElementsPanel">
     <Grid DockPanel.Dock="Top" Margin="0,0,0,8" ToolTip="Find any element by name, in every group (Ctrl+F)">
      <TextBox x:Name="ElemSearch" Tag="Search elements: cursor, hit300, clap..." Padding="30,6,8,6"/>
      <TextBlock Style="{StaticResource Icon}" Text="&#xE721;" Foreground="#7E7590" FontSize="12" Margin="11,0,0,0" HorizontalAlignment="Left" IsHitTestVisible="False"/>
     </Grid>
     <WrapPanel x:Name="CatPanel" DockPanel.Dock="Top" Margin="0,0,0,6"/>
     <ScrollViewer VerticalScrollBarVisibility="Auto"><StackPanel x:Name="ElemList"/></ScrollViewer>
    </DockPanel>
    <ScrollViewer x:Name="DesignPanel" Visibility="Collapsed" VerticalScrollBarVisibility="Auto">
     <WrapPanel>
      <Border Style="{StaticResource Card}" Width="592" BorderThickness="1.5">
       <Border.BorderBrush><LinearGradientBrush StartPoint="0,0" EndPoint="1,1"><GradientStop Color="#FF66AB" Offset="0"/><GradientStop Color="#8866FF" Offset="1"/></LinearGradientBrush></Border.BorderBrush>
       <StackPanel>
        <StackPanel Orientation="Horizontal">
         <TextBlock Style="{StaticResource Icon}" Text="&#xE945;" Foreground="#FF66AB" FontSize="16"/>
         <TextBlock Text="AI theme" Style="{StaticResource CardTitle}"/>
        </StackPanel>
        <TextBlock Style="{StaticResource Hint}" Margin="0,4,0,12"
                   Text="Describe a look. The AI picks combo, cursor, hit circle and number colours (plus hitsounds from one of your skins), then everything below is generated for you."/>
        <StackPanel Orientation="Horizontal" Margin="0,0,0,4">
         <RadioButton x:Name="AiLocal" GroupName="ai" Content="Local (LM Studio, Ollama)" IsChecked="True" ToolTip="Runs on your PC. Free, private, nothing leaves your computer."/>
         <RadioButton x:Name="AiClaude" GroupName="ai" Content="Claude API" ToolTip="Anthropic's cloud models. Needs an API key; each theme is one small paid request."/>
        </StackPanel>
        <DockPanel x:Name="AiUrlRow" Margin="0,0,0,8"><TextBlock Text="Server" Style="{StaticResource FieldLabel}"/>
         <TextBox x:Name="AiUrl" Tag="http://localhost:1234" ToolTip="LM Studio: http://localhost:1234 (Developer tab, Start Server)   Ollama: http://localhost:11434"/></DockPanel>
        <DockPanel x:Name="AiKeyRow" Margin="0,0,0,8" Visibility="Collapsed"><TextBlock Text="API key" Style="{StaticResource FieldLabel}"/>
         <PasswordBox x:Name="AiKey" ToolTip="From platform.claude.com (API keys). Saved encrypted for your Windows account only. Empty = use the ANTHROPIC_API_KEY variable."/></DockPanel>
        <DockPanel Margin="0,0,0,4"><TextBlock Text="Model" Style="{StaticResource FieldLabel}"/>
         <Button x:Name="AiRefresh" DockPanel.Dock="Right" Style="{StaticResource Ghost}" Margin="8,0,0,0" Padding="12,7" ToolTip="Ask the provider which models it has">
          <StackPanel Orientation="Horizontal"><TextBlock Style="{StaticResource Icon}" Text="&#xE72C;" FontSize="12"/><TextBlock Text="Load list"/></StackPanel>
         </Button>
         <TextBox x:Name="AiModel" Tag="Click Load list, or type a model id"/></DockPanel>
        <ListBox x:Name="AiModels" Margin="64,0,0,8" Visibility="Collapsed"/>
        <DockPanel Margin="0,4,0,0"><TextBlock Text="Theme" Style="{StaticResource FieldLabel}"/><TextBox x:Name="AiPrompt" Tag="e.g. deep ocean at night, neon cyan"/></DockPanel>
        <Button x:Name="AiGo" Margin="0,14,0,0" HorizontalAlignment="Left">
         <StackPanel Orientation="Horizontal"><TextBlock Style="{StaticResource Icon}" Text="&#xE945;"/><TextBlock Text="Make theme"/></StackPanel>
        </Button>
       </StackPanel>
      </Border>
      <Border Style="{StaticResource Card}">
       <StackPanel>
        <TextBlock Text="Cursor" Style="{StaticResource CardTitle}"/>
        <Image x:Name="CurPrev" Width="96" Height="96" Margin="0,10"/>
        <StackPanel Orientation="Horizontal" Margin="0,0,0,8">
         <TextBlock Text="Fill" Style="{StaticResource FieldLabel}"/><Border x:Name="CurFill" Style="{StaticResource Swatch}" Tag="#FF66AA"/>
         <TextBlock Text="Border" Style="{StaticResource FieldLabel}" Width="48"/><Border x:Name="CurBorder" Style="{StaticResource Swatch}" Tag="#FFFFFF"/>
        </StackPanel>
        <DockPanel><TextBlock Text="Size" Style="{StaticResource FieldLabel}"/><Slider x:Name="CurSize" Minimum="16" Maximum="40" Value="28"/></DockPanel>
        <CheckBox x:Name="CurGlow" Content="Glow" IsChecked="True"/>
        <TextBlock Text="Cursor trail" Style="{StaticResource Hint}" Margin="0,12,0,6"/>
        <WrapPanel>
         <RadioButton x:Name="TrailMatch" GroupName="trail" Content="Matching" IsChecked="True" ToolTip="Make a trail in the cursor colour"/>
         <RadioButton x:Name="TrailNone" GroupName="trail" Content="None" ToolTip="No trail at all"/>
         <RadioButton x:Name="TrailKeep" GroupName="trail" Content="Keep" ToolTip="Leave the current trail as it is"/>
        </WrapPanel>
        <Button x:Name="CurGo" Content="Generate &amp; use" Margin="0,14,0,0"/>
       </StackPanel>
      </Border>
      <Border Style="{StaticResource Card}">
       <StackPanel>
        <TextBlock Text="Hit circles" Style="{StaticResource CardTitle}"/>
        <TextBlock Text="osu! tints the circle and the approach circle with your combo colours." Style="{StaticResource Hint}"/>
        <Image x:Name="HcPrev" Width="96" Height="96" Margin="0,10"/>
        <StackPanel Orientation="Horizontal" Margin="0,0,0,8">
         <TextBlock Text="Ring" Style="{StaticResource FieldLabel}"/><Border x:Name="HcRing" Style="{StaticResource Swatch}" Tag="#FFFFFF"/>
         <TextBlock Text="Approach" Style="{StaticResource FieldLabel}" Width="62"/><Border x:Name="HcApproach" Style="{StaticResource Swatch}" Tag="#FFFFFF"/>
        </StackPanel>
        <DockPanel><TextBlock Text="Ring width" Style="{StaticResource FieldLabel}"/><Slider x:Name="HcWidth" Minimum="4" Maximum="30" Value="14"/></DockPanel>
        <CheckBox x:Name="HcOwnAp" Content="Approach circle in its own colour" Margin="0,0,0,6"
                  ToolTip="Uses the Approach colour above exactly, with any skin's circles. osu! always tints both circles with the combo colour, so this makes the combo colours white and paints the colours into the images. Limits: every circle uses your Combo1 colour, and maps with their own combo colours still tint both unless you ignore beatmap skins in osu!."/>
        <CheckBox x:Name="HcInstafade" Content="Instafade: gone the moment you hit"
                  ToolTip="Works on the selected skin's own circles and slider heads, no need to generate. The circle moves into the number images, which osu! removes instantly on hit, so there is no fade or grow effect. Untick to undo. Limits: every circle uses your Combo1 colour, combos above 9 show only their last digit, and the slider body still fades out at its end (osu! draws that itself, no skin can change it)."/>
        <Button x:Name="HcGo" Content="Generate &amp; use" Margin="0,14,0,0"/>
       </StackPanel>
      </Border>
      <Border Style="{StaticResource Card}">
       <StackPanel>
        <TextBlock Text="Numbers" Style="{StaticResource CardTitle}"/>
        <Image x:Name="NumPrev" Height="56" Margin="0,10" HorizontalAlignment="Left"/>
        <DockPanel Margin="0,0,0,8"><TextBlock Text="Font" Style="{StaticResource FieldLabel}"/><TextBox x:Name="NumFont" Text="Segoe UI Black" ToolTip="Any font installed on your PC"/></DockPanel>
        <StackPanel Orientation="Horizontal" Margin="0,0,0,4">
         <TextBlock Text="Fill" Style="{StaticResource FieldLabel}"/><Border x:Name="NumFill" Style="{StaticResource Swatch}" Tag="#FFFFFF"/>
         <TextBlock Text="Outline" Style="{StaticResource FieldLabel}" Width="52"/><Border x:Name="NumOutline" Style="{StaticResource Swatch}" Tag="#202030"/>
        </StackPanel>
        <CheckBox x:Name="NumDefault" Content="Hit circle numbers (default-0..9)" IsChecked="True"/>
        <CheckBox x:Name="NumScore" Content="Score numbers (score-0..9, x, %, comma, dot)" IsChecked="True"/>
        <Button x:Name="NumGo" Content="Generate &amp; use" Margin="0,14,0,0"/>
       </StackPanel>
      </Border>
      <Border Style="{StaticResource Card}">
       <StackPanel>
        <TextBlock Text="Recolor an image" Style="{StaticResource CardTitle}"/>
        <TextBlock x:Name="TintTarget" Text="Select an image element in Elements first." Style="{StaticResource Hint}"/>
        <Image x:Name="TintPrev" Width="96" Height="96" Margin="0,10"/>
        <StackPanel Orientation="Horizontal" Margin="0,0,0,8">
         <TextBlock Text="Colour" Style="{StaticResource FieldLabel}"/><Border x:Name="TintColor" Style="{StaticResource Swatch}" Tag="#66CCFF"/>
        </StackPanel>
        <DockPanel><TextBlock Text="Strength" Style="{StaticResource FieldLabel}"/><Slider x:Name="TintStrength" Minimum="0.1" Maximum="1" Value="0.8"/></DockPanel>
        <Button x:Name="TintGo" Content="Recolor &amp; use" Margin="0,14,0,0"/>
       </StackPanel>
      </Border>
      <Border Style="{StaticResource Card}">
       <StackPanel>
        <TextBlock Text="Hide in game" Style="{StaticResource CardTitle}"/>
        <TextBlock Style="{StaticResource Hint}" Text="Makes parts empty so osu! shows nothing there. To hide anything else (trail, 300s, hit lighting...), select it in Elements and choose None."/>
        <Button x:Name="HideHp" Style="{StaticResource Ghost}" Content="Hide HP bar" Margin="0,14,0,0" HorizontalAlignment="Left"/>
       </StackPanel>
      </Border>
     </WrapPanel>
    </ScrollViewer>
    <ScrollViewer x:Name="IniPanel" Visibility="Collapsed" VerticalScrollBarVisibility="Auto">
     <Border Style="{StaticResource Card}" Width="Auto" HorizontalAlignment="Left" Padding="20,16"><StackPanel x:Name="IniForm"/></Border>
    </ScrollViewer>
   </Grid>

   <GridSplitter x:Name="RightSplit" Grid.Column="3" Width="14" HorizontalAlignment="Stretch" ResizeBehavior="PreviousAndNext" Cursor="SizeWE" Background="Transparent"
                 ToolTip="Drag to resize the preview and selected element panel">
    <GridSplitter.Template><ControlTemplate TargetType="GridSplitter"><Border Background="Transparent"><Border Width="3" Height="40" CornerRadius="2" Background="#3A3245"/></Border></ControlTemplate></GridSplitter.Template>
   </GridSplitter>
   <!-- right: preview and the selected element (drag the gap to resize) -->
   <Border Grid.Column="4" Style="{StaticResource Panel}">
    <DockPanel>
     <StackPanel DockPanel.Dock="Top">
      <DockPanel Margin="0,0,0,8">
       <StackPanel DockPanel.Dock="Right" Orientation="Horizontal">
        <Button x:Name="StopSnd" Style="{StaticResource Round}" Width="26" Height="26" Content="&#xE71A;" FontSize="11" ToolTip="Stop the sound (Esc)"/>
        <Button x:Name="ZoomOut" Style="{StaticResource Round}" Width="26" Height="26" Margin="10,0,0,0" Content="&#xE71F;" FontSize="11" ToolTip="Zoom out (mouse wheel)"/>
        <Button x:Name="ZoomReset" Style="{StaticResource Ghost}" Padding="6,3" Margin="4,0" FontSize="11" Content="100%" MinWidth="46" ToolTip="Reset zoom and position"/>
        <Button x:Name="ZoomIn" Style="{StaticResource Round}" Width="26" Height="26" Content="&#xE8A3;" FontSize="11" ToolTip="Zoom in (mouse wheel)"/>
       </StackPanel>
       <TextBlock Text="PREVIEW" Style="{StaticResource Label}" Margin="2,0,0,0" VerticalAlignment="Center"/>
      </DockPanel>
      <Border x:Name="PvBox" CornerRadius="10" Height="190" ClipToBounds="True" Cursor="Hand"
              ToolTip="Click (or Z / X) to hear your hitsound: Ctrl clap, Shift finish, Alt whistle. Mouse wheel zooms, right-drag moves, drag the bar below to resize.">
       <Border.Background><LinearGradientBrush StartPoint="0,0" EndPoint="1,1"><GradientStop Color="#2E2238" Offset="0"/><GradientStop Color="#120F16" Offset="1"/></LinearGradientBrush></Border.Background>
       <Canvas x:Name="Preview" RenderOptions.BitmapScalingMode="HighQuality"/>
      </Border>
      <DockPanel Margin="0,4,0,0" ToolTip="How fast play mode goes, on osu!'s approach rate scale: lower = circles close in slower and come less often">
       <TextBlock x:Name="PaceText" DockPanel.Dock="Right" Text="AR 5" Width="74" TextAlignment="Right" Foreground="#A79FB3" FontSize="11" VerticalAlignment="Center"/>
       <TextBlock DockPanel.Dock="Left" Text="Play pace" Foreground="#A79FB3" FontSize="11" VerticalAlignment="Center" Margin="2,0,10,0"/>
       <Slider x:Name="PaceSlider" Minimum="1" Maximum="10" Value="5" IsSnapToTickEnabled="True" TickFrequency="0.5" VerticalAlignment="Center"/>
      </DockPanel>
      <Thumb x:Name="PvGrip" Height="12" Margin="0,0,0,10" Cursor="SizeNS" ToolTip="Drag to resize the preview">
       <Thumb.Template><ControlTemplate TargetType="Thumb"><Border Background="Transparent"><Border Width="40" Height="4" CornerRadius="2" Background="#4A4058"/></Border></ControlTemplate></Thumb.Template>
      </Thumb>
      <TextBlock Text="SELECTED ELEMENT" Style="{StaticResource Label}"/>
      <TextBlock x:Name="SelTitle" Text="Nothing selected" FontSize="16" FontWeight="SemiBold" TextTrimming="CharacterEllipsis"/>
      <StackPanel Orientation="Horizontal" Margin="0,10,0,12">
       <Button x:Name="ImportBtn" Style="{StaticResource Ghost}" Margin="0,0,8,0" Padding="12,7" IsEnabled="False" ToolTip="Use a png / wav / ogg / mp3 from your PC">
        <StackPanel Orientation="Horizontal"><TextBlock Style="{StaticResource Icon}" Text="&#xE8E5;" FontSize="12"/><TextBlock Text="Import"/></StackPanel>
       </Button>
       <Button x:Name="ResetBtn" Style="{StaticResource Ghost}" Padding="12,7" IsEnabled="False" ToolTip="Go back to what the base skin has">
        <StackPanel Orientation="Horizontal"><TextBlock Style="{StaticResource Icon}" Text="&#xE7A7;" FontSize="12"/><TextBlock Text="Reset"/></StackPanel>
       </Button>
      </StackPanel>
      <Grid Margin="0,10,0,0" ToolTip="Show only the skins whose name contains this. It stays while you click other elements.">
       <TextBox x:Name="CandSearch" Tag="Search your skins for this element" Padding="30,6,8,6"/>
       <TextBlock Style="{StaticResource Icon}" Text="&#xE721;" Foreground="#7E7590" FontSize="12" Margin="11,0,0,0" HorizontalAlignment="Left" IsHitTestVisible="False"/>
      </Grid>
     </StackPanel>
     <ScrollViewer VerticalScrollBarVisibility="Auto">
      <StackPanel x:Name="CandList">
       <TextBlock Style="{StaticResource Hint}" Text="Click any element in the middle. Your choices show up here: None to hide it, or any skin you have that contains it."/>
      </StackPanel>
     </ScrollViewer>
    </DockPanel>
   </Border>
  </Grid>

  <!-- footer: status and save -->
  <Border Grid.Row="2" Style="{StaticResource Panel}" Margin="0,14,0,0" Padding="14,10">
   <Grid>
    <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
    <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
     <TextBlock Style="{StaticResource Icon}" Text="&#xE946;" Foreground="#7E7590"/>
     <TextBlock x:Name="Status" Foreground="#CFC8D8" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/>
    </StackPanel>
    <StackPanel Grid.Column="1" Orientation="Horizontal">
     <TextBox x:Name="NewName" Width="220" Margin="0,0,8,0" Tag="New skin name" ToolTip="Name of the new skin folder"/>
     <Button x:Name="SaveNew" Margin="0,0,8,0" ToolTip="Saves into your Skins folder (Ctrl+S)">
      <StackPanel Orientation="Horizontal"><TextBlock Style="{StaticResource Icon}" Text="&#xE74E;"/><TextBlock Text="Save as new skin"/></StackPanel>
     </Button>
     <Button x:Name="ExportOsk" Style="{StaticResource Ghost}" Margin="0,0,8,0" ToolTip="One file you can share or double-click to import">
      <StackPanel Orientation="Horizontal"><TextBlock Style="{StaticResource Icon}" Text="&#xE72D;"/><TextBlock Text="Export .osk"/></StackPanel>
     </Button>
     <Button x:Name="Overwrite" Style="{StaticResource Ghost}" ToolTip="Changes the base skin itself. A backup zip is made first.">
      <StackPanel Orientation="Horizontal"><TextBlock Style="{StaticResource Icon}" Text="&#xE70F;"/><TextBlock Text="Overwrite base..."/></StackPanel>
     </Button>
    </StackPanel>
   </Grid>
  </Border>
 </Grid>
</Window>
'@

function Set-Swatch($s, $hex) { $s.Tag = $hex; $s.Background = B $hex }
function Get-Col($s) { [Windows.Media.ColorConverter]::ConvertFromString($s.Tag) }

function Select-Color($s) {
    Add-Type -AssemblyName System.Windows.Forms
    $d = [Windows.Forms.ColorDialog]::new(); $d.FullOpen = $true
    $c = Get-Col $s; $d.Color = [Drawing.Color]::FromArgb($c.R, $c.G, $c.B)
    if ($d.ShowDialog() -ne 'OK') { return $false }
    Set-Swatch $s ('#{0:X2}{1:X2}{2:X2}' -f $d.Color.R, $d.Color.G, $d.Color.B)
    $true
}

function Update-Count {
    $n = $script:over.Count
    $Status.Text = if ($n) { "$n element(s) changed. Save as a new skin, overwrite the base, or export .osk." } else { 'No changes yet.' }
}

function Play-Sound($file) {
    if (-not $file) { return }
    if ((Get-Item -LiteralPath $file).Length -lt 100) { $Status.Text = 'That sound is an empty file (the skin mutes it).'; return }
    # copy to a plain path first (skin folder names often contain # which breaks file URIs), once per file so fast tapping stays cheap
    $tmp = $script:soundCopies[$file]
    if (-not $tmp) {
        $tmp = Join-Path (New-WorkDir) ('pv' + [IO.Path]::GetExtension($file))
        [IO.File]::Copy($file, $tmp); $script:soundCopies[$file] = $tmp
    }
    $player.Source = [Windows.Media.Core.MediaSource]::CreateFromUri([uri]$tmp)
    $player.Play(); $script:playing = $file
}

# hides the skin list to give the elements more room; its width comes back when shown again
function Switch-Sidebar {
    if ($LeftPanel.Visibility -eq 'Visible') {
        $script:leftW = $LeftCol.ActualWidth
        $LeftCol.MinWidth = 0; $LeftCol.Width = [Windows.GridLength]::new(0); $LeftGap.Width = [Windows.GridLength]::new(0)
        $LeftPanel.Visibility = 'Collapsed'; $LeftSplit.Visibility = 'Collapsed'
    } else {
        $LeftCol.MinWidth = 180; $LeftCol.Width = [Windows.GridLength]::new([math]::Max(180.0, [double]$script:leftW)); $LeftGap.Width = [Windows.GridLength]::new(14)
        $LeftPanel.Visibility = 'Visible'; $LeftSplit.Visibility = 'Visible'
    }
}

function Stop-Sound { $player.Pause(); $player.Source = $null; $script:playing = $null }

# a play button plays, or stops the same sound if it's still playing
function Switch-Sound($file) {
    if ($script:playing -eq $file -and $player.PlaybackSession.PlaybackState -eq 'Playing') { Stop-Sound } else { Play-Sound $file }
}

# preview zoom and position: the 300 x 190 scene is centred in the box, then zoomed by pvZoom and moved by pvOx / pvOy
function Set-PvView {
    $bx = [math]::Max(0.0, ($PvBox.ActualWidth - 300) / 2); $by = [math]::Max(0.0, ($PvBox.ActualHeight - 190) / 2)
    $z = $script:pvZoom
    $Preview.RenderTransform = [Windows.Media.MatrixTransform]::new([Windows.Media.Matrix]::new($z, 0, 0, $z, $script:pvOx + $bx * $z, $script:pvOy + $by * $z))
    $ZoomReset.Content = '{0:0}%' -f ($z * 100)
}

# zoom by f around a point of the box (the mouse, or the centre for the buttons)
function Invoke-PvZoom($f, $px = $PvBox.ActualWidth / 2, $py = $PvBox.ActualHeight / 2) {
    $z = [math]::Min(8.0, [math]::Max(0.5, $script:pvZoom * $f)); $f = $z / $script:pvZoom
    $bx = [math]::Max(0.0, ($PvBox.ActualWidth - 300) / 2); $by = [math]::Max(0.0, ($PvBox.ActualHeight - 190) / 2)
    # keep the point under (px, py) in place: screen = z * (scene + base) + offset
    $script:pvOx = $f * ($script:pvOx + $script:pvZoom * $bx - $px) + $px - $z * $bx
    $script:pvOy = $f * ($script:pvOy + $script:pvZoom * $by - $py) + $py - $z * $by
    $script:pvZoom = $z; Set-PvView
}

# tap the preview (or press Z / X) to hear the current skin's hitsound: Ctrl = clap, Shift = finish, Alt = whistle
function Invoke-PreviewHit {
    $mods = [Windows.Input.Keyboard]::Modifiers; $mk = [Windows.Input.ModifierKeys]
    $key = if ($mods.HasFlag($mk::Control)) { 'normal-hitclap' } elseif ($mods.HasFlag($mk::Shift)) { 'normal-hitfinish' }
           elseif ($mods.HasFlag($mk::Alt)) { 'normal-hitwhistle' } else { 'normal-hitnormal' }
    $f = @(Get-Current $key) | Select-Object -First 1
    if ($f) { Play-Sound $f; Start-PreviewAnim }
    else { $Status.Text = "This skin has no $key, so osu! plays its own default (that one can't be played here)." }
}

function New-Preview($key, $file, [int]$size) {
    if (Test-Sound $key) {
        $b = [Windows.Controls.Button]::new(); $b.Style = $win.Resources['Round']
        $b.Content = [string][char]0xE768; $b.Width = $size; $b.Height = $size; $b.Tag = $file
        $b.IsEnabled = [bool]$file; $b.ToolTip = 'Play'
        $b.Add_Click({ param($s) Switch-Sound $s.Tag })
        return $b
    }
    $box = [Windows.Controls.Border]::new()
    $box.Width = $size; $box.Height = $size; $box.CornerRadius = [Windows.CornerRadius]::new(6)
    $box.Background = B '#15121A'   # dark so white images stay visible
    if ($file) {
        $img = [Windows.Controls.Image]::new(); $img.Source = Read-Bitmap $file 96; $img.Stretch = 'Uniform'
        $box.Child = $img
    }
    $box
}

function New-Text($text, $size, $color, $weight = 'Normal') {
    $t = [Windows.Controls.TextBlock]::new()
    $t.Text = $text; $t.FontSize = $size; $t.Foreground = B $color; $t.FontWeight = $weight; $t.TextTrimming = 'CharacterEllipsis'
    $t
}

# one element as a tile: preview, name, and where it comes from (pink = changed by you)
function New-ElemRow($key, $note) {
    $files = @(Get-Current $key)
    $row = [Windows.Controls.Border]::new(); $row.Style = $win.Resources['Tile']
    $row.Width = 136; $row.Padding = [Windows.Thickness]::new(8, 10, 8, 8); $row.Margin = [Windows.Thickness]::new(0, 0, 10, 10)
    $row.BorderThickness = [Windows.Thickness]::new(2); $row.Tag = $key
    $row.BorderBrush = B $(if ($script:selKeys.Contains([string]$key)) { '#FF66AB' } else { '#00000000' })
    $row.ToolTip = 'Click to select. Ctrl+click adds or removes it, Shift+click adds a range, so one choice changes them all.'

    $stack = [Windows.Controls.StackPanel]::new()
    $pv = New-Preview $key (Get-Thumb $files) 60; $pv.HorizontalAlignment = 'Center'; $pv.Margin = [Windows.Thickness]::new(0, 0, 0, 8)
    [void]$stack.Children.Add($pv)
    $name = New-Text $(if ($key -eq 'followpoint') { 'followpoint (line)' } else { $key }) 12 '#F2EEF6' 'SemiBold'; $name.HorizontalAlignment = 'Center'; $name.ToolTip = if ($key -eq 'followpoint') { 'followpoint: the guide line from one circle to the next' } else { $key }
    [void]$stack.Children.Add($name)
    $src = if ($note) { New-Text 'no @2x: blurry in HD' 11 '#FFB366' }
           elseif ($script:over.ContainsKey($key)) { New-Text $script:over[$key].Label 11 '#FF85BC' }
           elseif ($files.Count) { New-Text 'base skin' 11 '#8F86A0' }
           else { New-Text 'osu! default' 11 '#6F6780' }
    $src.HorizontalAlignment = 'Center'
    $src.ToolTip = if ($note) { $note } elseif ($files.Count -or $script:over.ContainsKey($key)) { $src.Text } else { "Not in this skin, so osu! uses its own default $key." }
    [void]$stack.Children.Add($src)
    $row.Child = $stack
    $row.Add_MouseLeftButtonUp({ param($s) Select-Element $s.Tag })
    $row
}

function New-TileGrid($keys, $note) {
    $wp = [Windows.Controls.WrapPanel]::new()
    foreach ($k in $keys) { [void]$wp.Children.Add((New-ElemRow $k $note)) }
    $wp
}

# the circle switches, where people look for them: instafade right here, the approach colour in Designer
function Add-CircleShortcut {
    $row = [Windows.Controls.WrapPanel]::new(); $row.Margin = [Windows.Thickness]::new(2, 0, 0, 12)
    $cb = [Windows.Controls.CheckBox]::new(); $cb.Content = $HcInstafade.Content; $cb.ToolTip = $HcInstafade.ToolTip; $cb.IsChecked = $HcInstafade.IsChecked
    $cb.VerticalAlignment = 'Center'; $cb.Margin = [Windows.Thickness]::new(0, 0, 18, 0)
    $cb.Add_Click({ param($s) $HcInstafade.IsChecked = $s.IsChecked; Switch-Instafade })
    $b = [Windows.Controls.Button]::new(); $b.Style = $win.Resources['Ghost']; $b.Padding = [Windows.Thickness]::new(14, 8, 14, 8)
    $b.Content = 'Approach circle colour: open Designer'
    $b.Add_Click({
            foreach ($rb in $TabPanel.Children) { if ($rb.Tag -eq 'DesignPanel') { $rb.IsChecked = $true } }
            $DesignPanel.UpdateLayout(); $HcOwnAp.BringIntoView()
        })
    [void]$row.Children.Add($cb); [void]$row.Children.Add($b)
    [void]$ElemList.Children.Add($row)
}

function Show-Category {
    $ElemList.Children.Clear()
    if ($script:cat -eq 'Circles') { Add-CircleShortcut }
    [void]$ElemList.Children.Add((New-TileGrid $CATALOG[$script:cat]))
}

function Show-Candidates {
    if ($script:selKeys.Count -gt 1) { Show-MultiCandidates; return }
    $SelTitle.ToolTip = $null
    $CandList.Children.Clear()
    $k = $script:selKey
    $SelTitle.Text = $k
    $ImportBtn.IsEnabled = $true
    $ResetBtn.IsEnabled = $script:over.ContainsKey($k)
    # first choice for every element: None (blank image / silent sound, so osu! shows or plays nothing)
    $card = [Windows.Controls.Border]::new(); $card.Style = $win.Resources['Tile']; $card.Cursor = 'Arrow'
    $card.Padding = [Windows.Thickness]::new(8); $card.Margin = [Windows.Thickness]::new(0, 0, 0, 8)
    $row = [Windows.Controls.DockPanel]::new()
    $ic = [Windows.Controls.Border]::new(); $ic.Width = 40; $ic.Height = 40; $ic.CornerRadius = [Windows.CornerRadius]::new(6)
    $ic.Background = B '#15121A'; $ic.Margin = [Windows.Thickness]::new(0, 0, 10, 0)
    $x = [Windows.Controls.TextBlock]::new(); $x.Style = $win.Resources['Icon']; $x.Text = [string][char]0xE711; $x.Margin = [Windows.Thickness]::new(0)
    $x.HorizontalAlignment = 'Center'; $x.Foreground = B '#7E7590'; $ic.Child = $x
    [Windows.Controls.DockPanel]::SetDock($ic, 'Left'); [void]$row.Children.Add($ic)
    $none = [Windows.Controls.Button]::new(); $none.Content = 'Use'; $none.Padding = [Windows.Thickness]::new(14, 6, 14, 6)
    $none.ToolTip = "Hide $k in game. (Leaving it out would show osu!'s default instead.)"
    $none.Add_Click({ Set-Override $script:selKey (New-EmptyElement $script:selKey) 'None (hidden)' })
    [Windows.Controls.DockPanel]::SetDock($none, 'Right'); [void]$row.Children.Add($none)
    $txt = [Windows.Controls.StackPanel]::new(); $txt.VerticalAlignment = 'Center'
    [void]$txt.Children.Add((New-Text 'None' 12 '#E6E0EC' 'SemiBold'))
    [void]$txt.Children.Add((New-Text $(if (Test-Sound $k) { 'silent: plays nothing' } else { 'hidden: shows nothing' }) 11 '#8F86A0'))
    [void]$row.Children.Add($txt)
    $card.Child = $row
    [void]$CandList.Children.Add($card)

    $any = $false; $cq = $CandSearch.Text.Trim().ToLowerInvariant()
    foreach ($d in $script:skinDirs) {
        if ($cq -and -not $d.Name.ToLowerInvariant().Contains($cq)) { continue }
        $files = @(Find-Element $d.FullName $k)
        if (-not $files.Count) { continue }
        $any = $true
        $card = [Windows.Controls.Border]::new(); $card.Style = $win.Resources['Tile']; $card.Cursor = 'Arrow'
        $card.Padding = [Windows.Thickness]::new(8); $card.Margin = [Windows.Thickness]::new(0, 0, 0, 8)
        $row = [Windows.Controls.DockPanel]::new()
        $pv = New-Preview $k (Get-Thumb $files) 40; $pv.Margin = [Windows.Thickness]::new(0, 0, 10, 0)
        [Windows.Controls.DockPanel]::SetDock($pv, 'Left'); [void]$row.Children.Add($pv)
        $use = [Windows.Controls.Button]::new(); $use.Content = 'Use'; $use.Padding = [Windows.Thickness]::new(14, 6, 14, 6)
        $use.Tag = @{ Files = $files; Label = "from $($d.Name)"; Dir = $d.FullName }; $use.ToolTip = "Use $k from this skin"
        $use.Add_Click({ param($s) if ($s.Tag.Dir -eq $script:baseDir) { Reset-Selected } else { Set-Override $script:selKey $s.Tag.Files $s.Tag.Label } })
        [Windows.Controls.DockPanel]::SetDock($use, 'Right'); [void]$row.Children.Add($use)
        $all = [Windows.Controls.Button]::new(); $all.Content = 'All'; $all.Style = $win.Resources['Ghost']
        $all.Padding = [Windows.Thickness]::new(12, 6, 12, 6); $all.Margin = [Windows.Thickness]::new(0, 0, 6, 0)
        $all.Tag = $d; $all.ToolTip = "Use every $($script:cat) element this skin has, not just this one"
        $all.Add_Click({ param($s) Use-Group $s.Tag })
        [Windows.Controls.DockPanel]::SetDock($all, 'Right'); [void]$row.Children.Add($all)
        $isBase = $d.FullName -eq $script:baseDir
        $name = New-Text $(if ($isBase) { "$($d.Name)  (base)" } else { $d.Name }) 12 $(if ($isBase) { '#FF85BC' } else { '#E6E0EC' })
        $name.VerticalAlignment = 'Center'; $name.ToolTip = $d.Name
        [void]$row.Children.Add($name)
        $card.Child = $row
        [void]$CandList.Children.Add($card)
    }
    if (-not $any) { $t = New-Text $(if ($cq) { "No skin named like '$($CandSearch.Text.Trim())' has this one. Clear the search to see all." } else { 'None of your skins has this one. Import your own, or choose None above.' }) 12 '#A79FB3'; $t.TextWrapping = 'Wrap'; [void]$CandList.Children.Add($t) }
    $isImage = -not (Test-Sound $k)
    $TintTarget.Text = if ($isImage) { "Recolors: $k" } else { 'Select an image element in Elements first.' }
}

# plain click selects one element; Ctrl+click adds/removes, Shift+click adds the range from the last one clicked
# several elements selected: each choice applies to all of them (a skin's version where it has one)
function Show-MultiCandidates {
    $CandList.Children.Clear()
    $keys = @($script:selKeys)
    $SelTitle.Text = "$($keys.Count) elements selected"; $SelTitle.ToolTip = $keys -join ', '
    $ImportBtn.IsEnabled = $true
    $ResetBtn.IsEnabled = [bool]@($keys | Where-Object { $script:over.ContainsKey($_) }).Count
    $imgs = @($keys | Where-Object { -not (Test-Sound $_) }).Count
    $TintTarget.Text = if ($imgs) { "Recolors $imgs selected image(s)" } else { 'Select an image element in Elements first.' }
    $hint = New-Text ($keys -join ', ') 11 '#8F86A0'; $hint.TextWrapping = 'Wrap'; $hint.Margin = [Windows.Thickness]::new(2, 0, 2, 10)
    [void]$CandList.Children.Add($hint)
    $cards = @(@{ Name = 'None'; Sub = 'hides images, mutes sounds'; Tag = 'none' })
    $cq = $CandSearch.Text.Trim().ToLowerInvariant()
    foreach ($d in $script:skinDirs) {
        if ($cq -and -not $d.Name.ToLowerInvariant().Contains($cq)) { continue }
        $have = @(foreach ($k in $keys) { $f = @(Find-Element $d.FullName $k); if ($f.Count) { @{ K = $k; F = $f } } })
        if (-not $have.Count) { continue }
        $isBase = $d.FullName -eq $script:baseDir
        $cards += @{ Name = $(if ($isBase) { "$($d.Name)  (base)" } else { $d.Name }); Sub = "has $($have.Count) of $($keys.Count)"; Tag = @{ Have = $have; Dir = $d.FullName; Skin = $d.Name } }
    }
    foreach ($c in $cards) {
        $card = [Windows.Controls.Border]::new(); $card.Style = $win.Resources['Tile']; $card.Cursor = 'Arrow'
        $card.Padding = [Windows.Thickness]::new(8); $card.Margin = [Windows.Thickness]::new(0, 0, 0, 8)
        $row = [Windows.Controls.DockPanel]::new()
        if ($c.Tag -eq 'none') {
            $pv = [Windows.Controls.Border]::new(); $pv.Width = 40; $pv.Height = 40; $pv.CornerRadius = [Windows.CornerRadius]::new(6); $pv.Background = B '#15121A'
            $x = [Windows.Controls.TextBlock]::new(); $x.Style = $win.Resources['Icon']; $x.Text = [string][char]0xE711; $x.Margin = [Windows.Thickness]::new(0)
            $x.HorizontalAlignment = 'Center'; $x.Foreground = B '#7E7590'; $pv.Child = $x
        } else { $h = $c.Tag.Have[0]; $pv = New-Preview $h.K (Get-Thumb $h.F) 40 }
        $pv.Margin = [Windows.Thickness]::new(0, 0, 10, 0)
        [Windows.Controls.DockPanel]::SetDock($pv, 'Left'); [void]$row.Children.Add($pv)
        $use = [Windows.Controls.Button]::new(); $use.Content = 'Use'; $use.Padding = [Windows.Thickness]::new(14, 6, 14, 6); $use.Tag = $c.Tag
        $use.ToolTip = if ($c.Tag -eq 'none') { 'Hide / mute every selected element' } else { "Use this skin's version of each selected element it has; the rest keep their current source" }
        $use.Add_Click({
                param($s)
                if ($s.Tag -eq 'none') { foreach ($k in @($script:selKeys)) { Set-Override $k (New-EmptyElement $k) 'None (hidden)' -Quiet }; $msg = "Set $($script:selKeys.Count) elements to None." }
                else {
                    foreach ($h in $s.Tag.Have) { if ($s.Tag.Dir -eq $script:baseDir) { [void]$script:over.Remove($h.K) } else { Set-Override $h.K $h.F "from $($s.Tag.Skin)" -Quiet } }
                    $msg = "Took $(@($s.Tag.Have).Count) of $($script:selKeys.Count) selected elements from $($s.Tag.Skin)."
                }
                Update-All; $Status.Text = $msg
            })
        [Windows.Controls.DockPanel]::SetDock($use, 'Right'); [void]$row.Children.Add($use)
        $txt = [Windows.Controls.StackPanel]::new(); $txt.VerticalAlignment = 'Center'
        $nm = New-Text $c.Name 12 '#E6E0EC' 'SemiBold'; $nm.ToolTip = $c.Name
        [void]$txt.Children.Add($nm); [void]$txt.Children.Add((New-Text $c.Sub 11 '#8F86A0'))
        [void]$row.Children.Add($txt)
        $card.Child = $row
        [void]$CandList.Children.Add($card)
    }
    if ($cards.Count -eq 1) { $t = New-Text $(if ($cq) { "No skin named like '$($CandSearch.Text.Trim())' has any of these." } else { 'None of your skins has any of these.' }) 12 '#A79FB3'; $t.TextWrapping = 'Wrap'; [void]$CandList.Children.Add($t) }
}

function Select-Element($key) {
    $mod = [Windows.Input.Keyboard]::Modifiers
    if ($mod -band [Windows.Input.ModifierKeys]::Control) {
        if (-not $script:selKeys.Contains($key)) { $script:selKeys.Add($key) }
        elseif ($script:selKeys.Count -gt 1) { [void]$script:selKeys.Remove($key); $key = $script:selKeys[$script:selKeys.Count - 1] }
    } elseif (($mod -band [Windows.Input.ModifierKeys]::Shift) -and $script:selKey) {
        $order = @(foreach ($c in $ElemList.Children) { if ($c -is [Windows.Controls.WrapPanel]) { foreach ($x in $c.Children) { [string]$x.Tag } } })
        $a = [array]::IndexOf($order, [string]$script:selKey); $b = [array]::IndexOf($order, [string]$key)
        $range = if ($a -ge 0 -and $b -ge 0) { $order[([math]::Min($a, $b))..([math]::Max($a, $b))] } else { @($key) }
        foreach ($x in $range) { if (-not $script:selKeys.Contains($x)) { $script:selKeys.Add($x) } }
    } else { $script:selKeys.Clear(); $script:selKeys.Add($key) }
    $script:selKey = $key
    Show-List; Show-Candidates; Update-Preview
    if ($script:selKeys.Count -gt 1) { $Status.Text = "$($script:selKeys.Count) elements selected. None, Use, Import, Reset and Designer recolor now change all of them." }
}

function Show-List { switch ($script:view) { 'missing' { Show-Missing } 'search' { Show-Search } default { Show-Category } } }

# every element whose name (or group) contains the search text, from all groups
function Show-Search {
    $q = $ElemSearch.Text.Trim(); $ql = $q.ToLowerInvariant()
    $ElemList.Children.Clear()
    $keys = @(foreach ($g in $CATALOG.Keys) { foreach ($k in $CATALOG[$g]) { if ("$k".ToLowerInvariant().Contains($ql) -or ($k -eq 'followpoint' -and 'follow point guide line between circles'.Contains($ql)) -or "$g".ToLowerInvariant().Contains($ql)) { $k } } })
    $tip = $ql -and 'instafade insta fade approach circle colour color'.Contains($ql)
    if ($tip) { Add-CircleShortcut }
    if (-not $keys.Count -and $tip) { return }
    if (-not $keys.Count) { [void]$ElemList.Children.Add((New-Text "No element matches '$q'. Try part of a name, like cursor, hit or clap." 12 '#A79FB3')); return }
    [void]$ElemList.Children.Add((New-TileGrid @($keys | Select-Object -Unique)))
}

# the group the preview should show: the open category, or the one the selected element belongs to (search, Missing parts)
function Get-ViewGroup {
    if ($script:view -eq 'cat') { return $script:cat }
    if ($script:selKey) { foreach ($g in $CATALOG.Keys) { if ($CATALOG[$g] -contains $script:selKey) { return $g } } }
    'Circles'
}

# every group's missing elements plus images that only have a standard-size version; rows are clickable to fix them
function Show-Missing {
    $ElemList.Children.Clear()
    $total = 0; $lowres = 0
    foreach ($g in $CATALOG.Keys) {
        if ($g -in 'Taiko & nightcore', 'Menu sounds') { continue }   # rarely skinned; osu!'s defaults are fine there
        $missing = @($CATALOG[$g] | Where-Object { -not @(Get-Current $_).Count })
        $sdOnly = @(if ($g -notin $SOUND_GROUPS) {
                $CATALOG[$g] | Where-Object { $f = @(Get-Current $_); $f.Count -and -not ($f -like '*@2x.png') }
            })
        if (-not ($missing.Count + $sdOnly.Count)) { continue }
        $total += $missing.Count; $lowres += $sdOnly.Count
        $h = New-Text ("{0}  -  {1} missing, {2} without @2x" -f $g, $missing.Count, $sdOnly.Count) 13 '#CFC8D8' 'SemiBold'
        $h.Margin = [Windows.Thickness]::new(2, 6, 0, 10)
        [void]$ElemList.Children.Add($h)
        $grid = New-TileGrid $missing
        foreach ($k in $sdOnly) { [void]$grid.Children.Add((New-ElemRow $k 'No @2x version: looks blurry on high resolution screens.')) }
        [void]$ElemList.Children.Add($grid)
    }
    if (-not ($total + $lowres)) { [void]$ElemList.Children.Add((New-Text 'Nothing missing: every element has a file, and every image has @2x.' 13 '#B3FF66')) }
    else { $Status.Text = "$total element(s) missing (osu! fills them from its default skin), $lowres image(s) without @2x. Click one to fix it." }
}

function Update-All {
    $why = if (Test-EffectsStale) { Update-CircleEffects }
    Update-Count; Show-List; if ($script:selKey) { Show-Candidates }; Update-Preview
    if ($why) { $Status.Text = $why }
}

# -Quiet skips the redraw, for generators that change many elements at once
function Set-Override($key, $files, $label, [switch]$Quiet) {
    $script:over[$key] = @{ Files = @($files); Label = $label }
    if (-not $Quiet) { Update-All }
}

# take every element of the current group that this skin has (e.g. all hitsounds from one skin)
function Use-Group($skin) {
    $n = 0
    foreach ($k in $CATALOG[$script:cat]) {
        $files = @(Find-Element $skin.FullName $k)
        if (-not $files.Count) { continue }
        if ($skin.FullName -eq $script:baseDir) { [void]$script:over.Remove($k) } else { Set-Override $k $files "from $($skin.Name)" -Quiet }
        $n++
    }
    Update-All
    $Status.Text = "Took $n $($script:cat) element(s) from $($skin.Name). Elements it doesn't have keep their current source."
}

# blank base plus generated cursor, trail, hit circles and numbers, so a new skin starts complete
function Use-StarterTemplate {
    $script:over.Clear()
    Set-Base $null
    Invoke-CursorGen; Invoke-CircleGen; Invoke-NumberGen
    Set-Ini 'General' 'Name' 'My Skin'; Update-IniForm
    $NewName.Text = 'My Skin'
    $script:starterParts = @{}; foreach ($k in $script:over.Keys) { $script:starterParts[$k] = @($script:over[$k].Files) -join '|' }
    $Status.Text = 'Starter template ready: cursor, hit circles and numbers generated. Change colours in Designer and skin.ini, or swap parts from your skins.'
}

function Reset-Selected {
    foreach ($k in @($script:selKeys)) { [void]$script:over.Remove($k) }
    Update-All
}

function Import-ForSelected {
    # one file for every selected element of the same kind (sound or image) as the last one clicked
    $k = $script:selKey; $snd = Test-Sound $k
    $keys = @($script:selKeys | Where-Object { (Test-Sound $_) -eq $snd })
    $dlg = [Microsoft.Win32.OpenFileDialog]::new()
    $dlg.Filter = if ($snd) { 'Sounds (wav, ogg, mp3)|*.wav;*.ogg;*.mp3' } else { 'Images|*.png;*.jpg;*.jpeg' }
    if ($dlg.ShowDialog() -ne $true) { return }
    $leaf = [IO.Path]::GetFileName($dlg.FileName)
    if ($snd) {
        foreach ($x in $keys) {
            $dest = Join-Path (New-WorkDir) ($x + [IO.Path]::GetExtension($dlg.FileName).ToLower())
            [IO.File]::Copy($dlg.FileName, $dest)
            Set-Override $x @($dest) "imported $leaf" -Quiet
        }
    } else {
        $bmp = Read-Bitmap $dlg.FileName
        foreach ($x in $keys) { Set-Override $x (Save-Pair $bmp $x) "imported $leaf (as @2x)" -Quiet }
    }
    Update-All
    if ($keys.Count -gt 1) { $Status.Text = "Imported $leaf into $($keys.Count) elements." }
}

function Show-IniForm {
    $script:iniBoxes = @{}
    $IniForm.Children.Clear()
    [void]$IniForm.Children.Add((New-Text 'Only these common settings are shown. Every other line in skin.ini is kept as it is.' 12 '#A79FB3'))
    foreach ($f in $INI_FIELDS) {
        $row = [Windows.Controls.StackPanel]::new(); $row.Orientation = 'Horizontal'; $row.Margin = [Windows.Thickness]::new(0, 10, 0, 0)
        $lbl = New-Text $f.K 13 '#E6E0EC'; $lbl.Width = 170; $lbl.VerticalAlignment = 'Center'
        $box = [Windows.Controls.TextBox]::new(); $box.Width = 240; $box.Tag = $f
        [void]$row.Children.Add($lbl); [void]$row.Children.Add($box)
        if ($f.Color) {
            $sw = [Windows.Controls.Border]::new(); $sw.Style = $win.Resources['Swatch']; $sw.Margin = [Windows.Thickness]::new(10, 0, 0, 0)
            $sw.Tag = '#000000'; $f.Swatch = $sw; $sw.DataContext = $box
            $sw.Add_MouseLeftButtonUp({ param($s) if (Select-Color $s) { $c = Get-Col $s; $s.DataContext.Text = "$($c.R),$($c.G),$($c.B)"; if (Test-EffectsStale) { Update-All } } })
            [void]$row.Children.Add($sw)
        }
        if ($f.Hint) { $h = New-Text $f.Hint 11 '#7E7590'; $h.VerticalAlignment = 'Center'; $h.Margin = [Windows.Thickness]::new(12, 0, 0, 0); [void]$row.Children.Add($h) }
        $box.Add_TextChanged({
                param($s)
                $fd = $s.Tag
                if ($fd.Swatch) {
                    $p = ($s.Text -replace '//.*').Trim() -split '\s*,\s*'
                    if ($p.Count -ge 3 -and ($p[0..2] -match '^\d{1,3}$').Count -eq 3) { Set-Swatch $fd.Swatch ('#{0:X2}{1:X2}{2:X2}' -f [int]$p[0], [int]$p[1], [int]$p[2]) }
                }
                if (-not $script:loadingIni) { Set-Ini $fd.S $fd.K $s.Text.Trim(); if ($fd.K -eq 'Combo1') { Update-Preview } }
            })
        if ($f.K -eq 'Combo1') { $box.Add_LostFocus({ if (Test-EffectsStale) { Update-All } }) }   # instafade holds this colour: redo it when you finish typing
        $script:iniBoxes[$f.K] = $box
        [void]$IniForm.Children.Add($row)
    }
}

function Update-IniForm {
    $script:loadingIni = $true
    foreach ($f in $INI_FIELDS) { $script:iniBoxes[$f.K].Text = Get-Ini $f.K }
    $script:loadingIni = $false
}

function Set-Base($dir) {
    Undo-CircleEffects; $HcOwnAp.IsChecked = $false; $HcInstafade.IsChecked = $false   # they were made from the old base
    # parts the starter template generated belong to it, not to you: drop them when another base is picked
    # (ones you changed since keep your change)
    if ($script:starterParts) {
        foreach ($k in @($script:starterParts.Keys)) {
            if ($script:over.ContainsKey($k) -and (@($script:over[$k].Files) -join '|') -eq $script:starterParts[$k]) { [void]$script:over.Remove($k) }
        }
        $script:starterParts = $null
    }
    $script:baseDir = $dir
    Read-Ini $dir
    Update-IniForm
    $NewName.Text = if ($dir) { "$([IO.Path]::GetFileName($dir)) (custom)" } else { 'My Skin' }
    Update-Count
    Show-List
    if ($script:selKey) { Show-Candidates }
    Update-Preview
}

function Invoke-CursorGen {
    $r = $CurSize.Value; $fill = Get-Col $CurFill; $edge = Get-Col $CurBorder; $c = [Windows.Point]::new(64, 64)
    $img = New-Canvas 128 128 {
        param($dc)
        if ($CurGlow.IsChecked) {
            $g = [Windows.Media.RadialGradientBrush]::new((New-Argb 150 $fill), (New-Argb 0 $fill))
            $dc.DrawEllipse($g, $null, $c, $r * 1.55, $r * 1.55)
        }
        $dc.DrawEllipse((New-Brush $fill), [Windows.Media.Pen]::new((New-Brush $edge), $r * 0.18), $c, $r, $r)
    }
    $CurPrev.Source = $img
    Set-Override 'cursor' (Save-Pair $img 'cursor') 'generated in Designer' -Quiet
    if ($TrailMatch.IsChecked) {
        $t = New-Canvas 128 128 { param($dc) $dc.DrawEllipse((New-Brush (New-Argb 170 $fill)), $null, $c, $r * 0.55, $r * 0.55) }
        Set-Override 'cursortrail' (Save-Pair $t 'cursortrail') 'generated in Designer' -Quiet
    } elseif ($TrailNone.IsChecked) {
        Set-Override 'cursortrail' (New-EmptyElement 'cursortrail') 'no trail' -Quiet
        Set-Override 'cursormiddle' (New-EmptyElement 'cursormiddle') 'no trail' -Quiet
    }
    Set-Ini 'General' 'CursorCentre' '1'; Update-IniForm; Update-All
}

function Get-Combo1 { Get-IniColor 'Combo1' ([Windows.Media.Color]::FromRgb(255, 102, 170)) }   # pink if missing or malformed in skin.ini

# the hit circle as it looks in game: Combo1 colour plus the ring (256px = @2x size)
function New-ColoredCircle {
    $w = $HcWidth.Value; $ring = Get-Col $HcRing; $combo = Get-Combo1; $c = [Windows.Point]::new(128, 128)
    $dark = [Windows.Media.Color]::FromRgb([byte]($combo.R * 0.8), [byte]($combo.G * 0.8), [byte]($combo.B * 0.8))
    New-Canvas 256 256 {
        param($dc)
        $dc.DrawEllipse([Windows.Media.RadialGradientBrush]::new((New-Argb 255 $combo), $dark), $null, $c, 118, 118)
        $dc.DrawEllipse($null, [Windows.Media.Pen]::new((New-Brush $ring), $w), $c, 118 - $w / 2, 118 - $w / 2)
    }
}

# default-0..9 from the Numbers card
function Set-HitNumbers {
    $font = $NumFont.Text.Trim(); if (-not $font) { $font = 'Segoe UI' }
    $fill = Get-Col $NumFill; $edge = Get-Col $NumOutline
    foreach ($i in 0..9) { Set-Override "default-$i" (Save-Pair (New-Glyph "$i" $font 64 $fill $edge) "default-$i") "generated ($font)" -Quiet }
    Set-Ini 'Fonts' 'HitCirclePrefix' ''   # our files are default-N in the skin root
    Set-Ini 'Fonts' 'HitCircleOverlap' ''
}

# ---- circle effects: switches that rework the skin's own circles and can be undone.
# Each remembers what it replaced; anything you change afterwards stays as you left it.
function Set-EffectPart($state, $key, $files, $label) {
    $was = $script:over[$key]
    Set-Override $key $files $label -Quiet
    $state.Over[$key] = @{ Was = $was; Now = $script:over[$key] }
}

function Set-EffectIni($state, $section, $key, $value) {
    $state.Ini[$key] = @{ S = $section; Was = (Get-Ini $key); Now = $value }
    Set-Ini $section $key $value
}

function Undo-Effect($state) {
    if (-not $state) { return }
    foreach ($k in $state.Over.Keys) {
        if (-not [object]::ReferenceEquals($script:over[$k], $state.Over[$k].Now)) { continue }
        if ($state.Over[$k].Was) { $script:over[$k] = $state.Over[$k].Was } else { [void]$script:over.Remove($k) }
    }
    foreach ($k in $state.Ini.Keys) { $i = $state.Ini[$k]; if ((Get-Ini $k) -eq $i.Now) { Set-Ini $i.S $k $i.Was } }
}

function Undo-CircleEffects {
    if (-not ($script:ownAp -or $script:insta)) { return }
    Undo-Effect $script:ownAp; $script:ownAp = $null   # applied last, so undone first
    Undo-Effect $script:insta; $script:insta = $null
    Update-IniForm
}

# applies the ticked switches again from the skin's real parts; returns why one could not be applied (and unticks it)
function Update-CircleEffects {
    Undo-CircleEffects
    $why = $null
    if ($HcInstafade.IsChecked) { $why = Set-Instafade; if ($why) { $HcInstafade.IsChecked = $false } }
    if ($HcOwnAp.IsChecked) { $w = Set-OwnApproach; if ($w) { $HcOwnAp.IsChecked = $false; $why = $w } }
    Update-IniForm
    $why
}

# you picked another circle, number or Combo1 colour while a switch is on: its images are out of date
function Test-EffectsStale {
    foreach ($s in $script:insta, $script:ownAp) {
        if ($s) { foreach ($k in $s.Over.Keys) { if (-not [object]::ReferenceEquals($script:over[$k], $s.Over[$k].Now)) { return $true } } }
    }
    [bool]($script:insta -and -not $script:ownAp -and $script:insta.Circle -ne (Get-Combo1))
}

# the files osu! uses for a hit circle digit; skin.ini can point them to another name or folder (HitCirclePrefix: Fonts/hit/default)
function Get-HitNumberFiles($i) {
    if ($script:over.ContainsKey("default-$i")) { return @(Get-Current "default-$i") }
    $prefix = ((Get-Ini 'HitCirclePrefix') -replace '//.*').Trim(); if (-not $prefix) { $prefix = 'default' }
    @(Find-Element $script:baseDir "$prefix-$i")
}

# the numbers already hold the whole circle: big images that overlap (almost) completely
function Test-InstafadeNumbers {
    $f = @(Get-HitNumberFiles 1)[0]; if (-not $f) { return $false }
    $w = (Read-Bitmap $f).PixelWidth * $(if ($f -like '*@2x.png') { 0.5 } else { 1 })
    $overlap = 0; [void][int]::TryParse(((Get-Ini 'HitCircleOverlap') -replace '//.*').Trim(), [ref]$overlap)
    $w -ge 100 -and $overlap -ge $w * 0.75
}

# What instafade needs besides the numbers. Without slider start circle files osu! draws a slider head like a normal circle.
# And numbers only vanish from skin version 2 on (version 1, also when skin.ini has no Version, grows and fades them with the circle).
function Set-InstafadeHeads($state) {
    foreach ($k in 'sliderstartcircle', 'sliderstartcircleoverlay') { if (@(Get-Current $k).Count) { Set-EffectPart $state $k @() 'instafade (removed: same as the hit circle)' } }
    $v = ((Get-Ini 'Version') -replace '//.*').Trim(); $n = 0.0
    if (-not $v -or ([double]::TryParse($v, 'Float', [Globalization.CultureInfo]::InvariantCulture, [ref]$n) -and $n -lt 2)) { Set-EffectIni $state 'General' 'Version' '2.0' }
}

# Instafade from the skin's own art: circle (in the Combo1 colour), overlay and digit go into the number images,
# which osu! removes the instant you hit, and the circle images become empty. Slider heads follow (Set-InstafadeHeads).
# osu! draws the numbers at 0.8 scale, so the circle goes in at 1 / 0.8 = 1.25 to keep its size. Returns why it can't, or nothing.
function Set-Instafade {
    if (-not @(Get-Current 'hitcircle').Count) { return 'This skin has no hit circle of its own. Pick one in Elements > Circles, or click Generate & use in Designer, then tick Instafade.' }
    if (Test-InstafadeNumbers) { return 'This skin already has instafade: its circles are inside the number images.' }

    $hc = Get-SkinImage 'hitcircle'; $ov = Get-SkinImage 'hitcircleoverlay'
    if (-not $hc -and -not $ov) { return 'The hit circle is hidden in this skin, so there is nothing to make instafade from.' }
    $combo = Get-Combo1
    if ($hc) { $hc.Bmp = Get-Tinted $hc.Bmp $combo -Multiply }
    $numberOnTop = (Get-Ini 'HitCircleOverlayAboveNumber') -match '^0' -or (Get-Ini 'HitCircleOverlayAboveNumer') -match '^0'   # osu! accepts both spellings
    $nums = foreach ($i in 0..9) {
        $files = @(Get-HitNumberFiles $i)
        if ($files.Count) { $b = Read-Bitmap $files[0]; @{ Bmp = $b; Scale = $(if ($files[0] -like '*@2x.png') { 0.5 } else { 1 }) } }
        else { $font = $NumFont.Text.Trim(); if (-not $font) { $font = 'Segoe UI' }; @{ Bmp = (New-Glyph "$i" $font 64 (Get-Col $NumFill) (Get-Col $NumOutline)); Scale = 0.5 } }   # osu!'s default digits: stand-ins
    }
    # sizes in @2x pixels
    $parts = @(foreach ($p in @($hc, $ov)) { if ($p) { @{ Bmp = $p.Bmp; W = $p.Bmp.PixelWidth * $p.Scale * 2.5; H = $p.Bmp.PixelHeight * $p.Scale * 2.5; Ov = [object]::ReferenceEquals($p, $ov) } } })
    $size = 2; foreach ($p in $parts) { $size = [math]::Max($size, [math]::Max($p.W, $p.H)) }
    foreach ($n in $nums) { $size = [math]::Max($size, 2 * $n.Scale * [math]::Max($n.Bmp.PixelWidth, $n.Bmp.PixelHeight)) }
    $size = [int](2 * [math]::Ceiling($size / 2))
    $state = @{ Circle = $combo; Ini = @{}; Over = @{} }
    foreach ($i in 0..9) {
        $n = $nums[$i]; $nw = $n.Bmp.PixelWidth * $n.Scale * 2; $nh = $n.Bmp.PixelHeight * $n.Scale * 2
        $digit = @{ Bmp = $n.Bmp; W = $nw; H = $nh }
        $layers = @($parts | Where-Object { -not $_.Ov }) + $(if ($numberOnTop) { @($parts | Where-Object { $_.Ov }) + $digit } else { @($digit) + @($parts | Where-Object { $_.Ov }) })
        $img = New-Canvas $size $size { param($dc) foreach ($l in $layers) { $dc.DrawImage($l.Bmp, [Windows.Rect]::new(($size - $l.W) / 2, ($size - $l.H) / 2, $l.W, $l.H)) } }
        Set-EffectPart $state "default-$i" (Save-Pair $img "default-$i") 'instafade'
    }
    foreach ($k in 'hitcircle', 'hitcircleoverlay') { Set-EffectPart $state $k (New-EmptyElement $k) 'instafade (inside the numbers)' }
    Set-InstafadeHeads $state
    Set-EffectIni $state 'Fonts' 'HitCirclePrefix' ''
    Set-EffectIni $state 'Fonts' 'HitCircleOverlap' "$($size / 2)"   # digits stack exactly, the last one covers the rest
    $script:insta = $state
}

function Switch-Instafade {
    $why = Update-CircleEffects; Update-All
    $Status.Text = if ($why) { $why } elseif ($HcInstafade.IsChecked) { "Instafade is on, made from this skin's own circle and numbers. Every circle uses Combo1. Untick to go back." } else { "Instafade is off. The skin's own circle and numbers are back." }
}

# osu! multiplies the circle AND the approach circle by the combo colour. To give the approach circle its own colour,
# the combo colours become white (= no change) and both colours are painted into the images instead.
# Returns why it can't, or nothing.
function Set-OwnApproach {
    if (-not @(Get-Current 'hitcircle').Count) { return 'This skin has no hit circle to colour yet. Pick one in Elements > Circles, or click Generate & use first.' }   # osu!'s default circle would turn white
    $circle = Get-Combo1; $ap = Get-Col $HcApproach
    $state = @{ Circle = $circle; Ini = @{}; Over = @{} }
    foreach ($k in 'hitcircle', 'sliderstartcircle', 'sliderendcircle', 'lighting', 'approachcircle') {
        $f = @(Get-Current $k)[0]
        if ($f) { $bmp = Read-Bitmap $f; if ($bmp.PixelWidth -le 2) { continue } }   # hidden (None, instafade)
        elseif ($k -ne 'approachcircle') { continue }
        else { $bmp = New-Canvas 256 256 { param($dc) $dc.DrawEllipse($null, [Windows.Media.Pen]::new([Windows.Media.Brushes]::White, 7), [Windows.Point]::new(128, 128), 124, 124) } }
        $out = if ($k -eq 'approachcircle') { Get-Tinted $bmp $ap -Paint } else { Get-Tinted $bmp $circle -Multiply }
        $files = if (-not $f -or $f -like '*@2x.png') { Save-Pair $out $k } else { $p = Join-Path (New-WorkDir) "$k.png"; Save-Png $out $p; @($p) }
        Set-EffectPart $state $k $files 'own colour (not the combo colour)'
    }
    foreach ($i in 1..8) { if ($i -le 2 -or (Get-Ini "Combo$i")) { Set-EffectIni $state 'Colours' "Combo$i" '255,255,255' } }
    if (-not (Get-Ini 'SliderTrackOverride')) { Set-EffectIni $state 'Colours' 'SliderTrackOverride' "$($circle.R),$($circle.G),$($circle.B)" }   # or sliders would turn white too
    $script:ownAp = $state
}

# the Designer checkbox (and a new Approach colour while it is ticked)
function Switch-OwnApproach {
    $why = Update-CircleEffects; Update-All
    $Status.Text = if ($why) { $why } elseif ($HcOwnAp.IsChecked) { 'The approach circle has its own colour now. Circles use your Combo1 colour. Untick to go back.' } else { 'The approach circle follows your combo colours again.' }
}

function Invoke-CircleGen {
    Undo-CircleEffects   # applied again at the end, on the new circle
    $w = $HcWidth.Value; $ring = Get-Col $HcRing; $ap = Get-Col $HcApproach; $c = [Windows.Point]::new(128, 128)
    $HcPrev.Source = New-ColoredCircle
    $white = [Windows.Media.RadialGradientBrush]::new([Windows.Media.Colors]::White, [Windows.Media.Color]::FromRgb(208, 208, 214))
    $circle = New-Canvas 256 256 { param($dc) $dc.DrawEllipse($white, $null, $c, 118, 118) }
    $overlay = New-Canvas 256 256 { param($dc) $dc.DrawEllipse($null, [Windows.Media.Pen]::new((New-Brush $ring), $w), $c, 118 - $w / 2, 118 - $w / 2) }
    $approach = New-Canvas 256 256 { param($dc) $dc.DrawEllipse($null, [Windows.Media.Pen]::new((New-Brush $ap), 7), $c, 124, 124) }
    Set-Override 'hitcircle' (Save-Pair $circle 'hitcircle') 'generated in Designer' -Quiet
    Set-Override 'hitcircleoverlay' (Save-Pair $overlay 'hitcircleoverlay') 'generated in Designer' -Quiet
    Set-Override 'approachcircle' (Save-Pair $approach 'approachcircle') 'generated in Designer' -Quiet
    if (Test-InstafadeNumbers) { Set-HitNumbers }   # the skin's numbers hold its old circle: use plain digits
    $why = Update-CircleEffects
    Update-All
    if ($why) { $Status.Text = $why }
}

# one click: every HP bar part becomes empty
function Hide-HpBar {
    foreach ($k in $HP_BAR) { Set-Override $k (New-EmptyElement $k) 'hidden' -Quiet }
    Update-All
    $Status.Text = 'HP bar hidden. Reset its parts in Elements > Interface to bring it back.'
}

function Invoke-NumberGen {
    $font = $NumFont.Text.Trim(); if (-not $font) { $font = 'Segoe UI' }
    $fill = Get-Col $NumFill; $edge = Get-Col $NumOutline
    if ($NumDefault.IsChecked) { Undo-CircleEffects; Set-HitNumbers; [void](Update-CircleEffects) }
    if ($NumScore.IsChecked) {
        Set-Ini 'Fonts' 'ScorePrefix' ''
        $chars = [ordered]@{ 'score-x' = 'x'; 'score-percent' = '%'; 'score-comma' = ','; 'score-dot' = '.' }
        foreach ($i in 0..9) { $chars["score-$i"] = "$i" }
        foreach ($k in $chars.Keys) { Set-Override $k (Save-Pair (New-Glyph $chars[$k] $font 56 $fill $edge) $k) "generated ($font)" -Quiet }
    }
    $NumPrev.Source = New-Glyph '0123' $font 64 $fill $edge
    Update-All
}

function Get-Tinted($bmp, $color, [double]$strength = 1, [switch]$Multiply, [switch]$Paint) {
    $src = [Windows.Media.Imaging.FormatConvertedBitmap]::new($bmp, [Windows.Media.PixelFormats]::Bgra32, $null, 0)
    $stride = $src.PixelWidth * 4
    $px = [byte[]]::new($stride * $src.PixelHeight); $src.CopyPixels($px, $stride, 0)
    if ($Multiply) { [Px]::Mul($px, $color.R, $color.G, $color.B) }
    elseif ($Paint) { [Px]::Paint($px, $color.R, $color.G, $color.B) }
    else { [Px]::Tint($px, $color.R, $color.G, $color.B, $strength) }
    [Windows.Media.Imaging.BitmapSource]::Create($src.PixelWidth, $src.PixelHeight, 96, 96, [Windows.Media.PixelFormats]::Bgra32, $null, $px, $stride)
}

# current image for a key, with the factor that converts its pixels to standard-size pixels (@2x = 0.5); falls back to frame 0 of an animation
function Get-SkinImage($key) {
    # like osu!, animation frames (key-0, key-1, ...) win over the plain image: many skins ship a 1x1 hit100.png next to the real hit100-0.png
    $files = @(Get-Current $key)
    $frames = @(Get-Frames $files $key); if ($frames.Count) { $files = $frames }
    if ($key -eq 'followpoint') { $files = @(Get-Thumb $files) }   # its first frames are the line fading in
    foreach ($f in $files) {
        if (-not $f) { continue }
        $b = Read-Bitmap $f
        if ($b.PixelWidth -gt 2) { return @{ Bmp = $b; Scale = $(if ($f -like '*@2x.png') { 0.5 } else { 1 }) } }
    }
    $null   # missing, or None (blank)
}

# places an image centred on x, y at k times its standard size
function Add-PreviewImage($img, $x, $y, $k) {
    $e = [Windows.Controls.Image]::new(); $e.Source = $img.Bmp
    $e.Width = $img.Bmp.PixelWidth * $img.Scale * $k; $e.Height = $img.Bmp.PixelHeight * $img.Scale * $k
    [Windows.Controls.Canvas]::SetLeft($e, $x - $e.Width / 2); [Windows.Controls.Canvas]::SetTop($e, $y - $e.Height / 2)
    [void]$Preview.Children.Add($e); $e
}

# an R,G,B colour from skin.ini, or the default when it's missing or malformed

function Add-PvText($text, $x, $y, $size = 10, $color = '#7E7590') {
    $t = New-Text $text $size $color; [Windows.Controls.Canvas]::SetLeft($t, $x); [Windows.Controls.Canvas]::SetTop($t, $y); [void]$Preview.Children.Add($t); $t
}

# one element scaled to fit a box (never above its standard size); a note when the skin uses osu!'s default
function Add-PvFit($key, $x, $y, $w, $h, $max = 1) {
    $i = Get-SkinImage $key
    if (-not $i) { $t = Add-PvText "$key`nosu! default" ($x - $w / 2 + 4) ($y - 10) 9; $t.TextAlignment = 'Center'; $t.Width = $w - 8; return }
    $k = [math]::Min($max, [math]::Min($w / ($i.Bmp.PixelWidth * $i.Scale), $h / ($i.Bmp.PixelHeight * $i.Scale)))
    [void](Add-PreviewImage $i $x $y $k)
}

function Show-PvCircle($x, $y, $k, $num = 1, [switch]$Approach) {
    $combo = Get-Combo1
    $hc = Get-SkinImage 'hitcircle'
    if ($hc) { $hc.Bmp = Get-Tinted $hc.Bmp $combo -Multiply; [void](Add-PreviewImage $hc $x $y $k) }
    elseif (-not (Get-SkinImage 'default-1')) {   # no circle at all (not instafade): sketch osu!'s default
        $d = 122 * $k; $el = [Windows.Shapes.Ellipse]::new(); $el.Width = $d; $el.Height = $d; $el.Fill = New-Brush $combo
        $el.Stroke = [Windows.Media.Brushes]::White; $el.StrokeThickness = 8 * $k
        [Windows.Controls.Canvas]::SetLeft($el, $x - $d / 2); [Windows.Controls.Canvas]::SetTop($el, $y - $d / 2); [void]$Preview.Children.Add($el)
    }
    $i = Get-SkinImage 'hitcircleoverlay'; if ($i) { [void](Add-PreviewImage $i $x $y $k) }
    $i = Get-SkinImage "default-$num"; if ($i) { [void](Add-PreviewImage $i $x $y ($k * 0.8)) }   # osu! draws hit circle numbers at 0.8 scale
    if (-not $Approach) { return }
    $ap = Get-SkinImage 'approachcircle'
    if ($ap) {
        $ap.Bmp = Get-Tinted $ap.Bmp $combo -Multiply
        $e = Add-PreviewImage $ap $x $y $k
        $e.RenderTransformOrigin = [Windows.Point]::new(0.5, 0.5)
        $script:apScale = [Windows.Media.ScaleTransform]::new(1.35, 1.35); $e.RenderTransform = $script:apScale   # resting size while paused
        if ($win.IsActive) { Start-PreviewAnim }
    }
}

# where osu! puts the follow points between two circles: every 32 osu! pixels, starting 48 from each centre
# ($k = circle scale in the preview; 0.57 = circle scale in osu! at CS 4)
function Get-FollowSteps($dist, $k) { $u = $k / 0.57; for ($d = 48 * $u; $d -lt $dist - 48 * $u; $d += 32 * $u) { $d } }

# one follow point, turned towards the next circle; no file = a small dot standing in for osu!'s default
function Add-FollowPoint($img, $x, $y, $deg, $k) {
    if ($img) { $e = Add-PreviewImage $img $x $y $k }
    else {
        $e = [Windows.Shapes.Ellipse]::new(); $e.Width = 12 * $k; $e.Height = 12 * $k; $e.Fill = [Windows.Media.Brushes]::White
        [Windows.Controls.Canvas]::SetLeft($e, $x - 6 * $k); [Windows.Controls.Canvas]::SetTop($e, $y - 6 * $k); [void]$Preview.Children.Add($e)
    }
    $e.RenderTransformOrigin = [Windows.Point]::new(0.5, 0.5); $e.RenderTransform = [Windows.Media.RotateTransform]::new($deg); $e
}

# two circles with the guide line (followpoint) between them
function Show-PvCircles {
    $k = 0.6; $x1 = 62; $y1 = 105; $x2 = 240; $y2 = 60
    $img = Get-SkinImage 'followpoint'
    if ($img -or -not @(Get-Current 'followpoint').Count) {   # a blank file = the skin hides it
        $dx = $x2 - $x1; $dy = $y2 - $y1; $dist = [math]::Sqrt($dx * $dx + $dy * $dy); $deg = [math]::Atan2($dy, $dx) * 180 / [math]::PI
        foreach ($d in Get-FollowSteps $dist $k) { [void](Add-FollowPoint $img ($x1 + $dx * $d / $dist) ($y1 + $dy * $d / $dist) $deg $k) }
    }
    Show-PvCircle $x2 $y2 $k 2
    Show-PvCircle $x1 $y1 $k 1 -Approach
    Show-PvCursor 205 145 $k
}

# cursor with its trail behind it (dx, dy = where the trail comes from)
function Show-PvCursor($x, $y, $k, $dx = -11, $dy = -6) {
    $t = Get-SkinImage 'cursortrail'
    $s = $k / 0.75
    if ($t) { foreach ($j in 5..1) { $e = Add-PreviewImage $t ($x + $j * $dx * $s) ($y + $j * $dy * $s) $k; $e.Opacity = 1 - $j * 0.16 } }
    $c = Get-SkinImage 'cursor'
    if ($c) { [void](Add-PreviewImage $c $x $y $k) } else { [void](Add-PvText 'cursor: osu! default' 10 8) }
    $m = Get-SkinImage 'cursormiddle'; if ($m) { [void](Add-PreviewImage $m $x $y $k) }
}

function Show-PvSlider {
    $k = 0.55; $x1 = 60; $x2 = 245; $y = 95; $bx = 165
    $combo = Get-Combo1
    $border = Get-IniColor 'SliderBorder' ([Windows.Media.Colors]::White)
    $track = Get-IniColor 'SliderTrackOverride' ([Windows.Media.Color]::FromRgb([byte]($combo.R * 0.55), [byte]($combo.G * 0.55), [byte]($combo.B * 0.55)))
    foreach ($b in @(@{ C = $border; W = 118 * $k }, @{ C = $track; W = 104 * $k })) {   # body: border, then track (osu! draws these itself)
        $l = [Windows.Shapes.Line]::new(); $l.X1 = $x1; $l.X2 = $x2; $l.Y1 = $y; $l.Y2 = $y
        $l.Stroke = New-Brush $b.C; $l.StrokeThickness = $b.W; $l.StrokeStartLineCap = 'Round'; $l.StrokeEndLineCap = 'Round'
        [void]$Preview.Children.Add($l)
    }
    $i = Get-SkinImage 'sliderscorepoint'; if ($i) { [void](Add-PreviewImage $i 205 $y $k) }
    $i = Get-SkinImage 'reversearrow'; if ($i) { [void](Add-PreviewImage $i $x2 $y $k) }
    $sc = Get-SkinImage 'sliderstartcircle'
    if ($sc) {
        $sc.Bmp = Get-Tinted $sc.Bmp $combo -Multiply; [void](Add-PreviewImage $sc $x1 $y $k)
        $i = Get-SkinImage 'sliderstartcircleoverlay'; if ($i) { [void](Add-PreviewImage $i $x1 $y $k) }
        $i = Get-SkinImage 'default-1'; if ($i) { [void](Add-PreviewImage $i $x1 $y ($k * 0.8)) }
    } else { Show-PvCircle $x1 $y $k }   # osu! uses the hit circle for the head when there is no sliderstartcircle
    $i = Get-SkinImage 'sliderb'; if (-not $i) { $i = Get-SkinImage 'sliderb0' }
    if ($i) { [void](Add-PreviewImage $i $bx $y $k) }
    $i = Get-SkinImage 'sliderfollowcircle'; if ($i) { [void](Add-PreviewImage $i $bx $y $k) }
    Show-PvCursor $bx $y $k -12 0
}

# HP bar top left, key overlay on the right, like the in-game layout
function Show-PvHud {
    $k = 0.4
    $bg = Get-SkinImage 'scorebar-bg'
    if ($bg) { [void](Add-PreviewImage $bg (8 + $bg.Bmp.PixelWidth * $bg.Scale * $k / 2) (8 + $bg.Bmp.PixelHeight * $bg.Scale * $k / 2) $k) }
    $marker = Get-SkinImage 'scorebar-marker'
    $col = Get-SkinImage 'scorebar-colour'
    $ox = if ($marker) { 12 } else { 5 }; $oy = if ($marker) { 13 } else { 16 }   # osu!'s fill offsets inside the bar
    $endX = 8 + $ox * $k + 150; $midY = 8 + $oy * $k
    if ($col) {
        $w = $col.Bmp.PixelWidth * $col.Scale * $k; $h = $col.Bmp.PixelHeight * $col.Scale * $k
        $e = Add-PreviewImage $col (8 + $ox * $k + $w / 2) (8 + $oy * $k + $h / 2) $k
        $e.Clip = [Windows.Media.RectangleGeometry]::new([Windows.Rect]::new(0, 0, $w * 0.7, $h))   # 70% HP
        $endX = 8 + $ox * $k + $w * 0.7; $midY = 8 + $oy * $k + $h / 2
    }
    $ki = if ($marker) { $marker } else { Get-SkinImage 'scorebar-ki' }
    if ($ki) { [void](Add-PreviewImage $ki $endX $midY $k) }
    if (-not ($bg -or $col)) { [void](Add-PvText 'HP bar: osu! default (or hidden)' 10 10) }

    $x = 278
    $ib = Get-SkinImage 'inputoverlay-background'
    if ($ib) {
        $e = Add-PreviewImage $ib $x 100 $k; $e.RenderTransformOrigin = [Windows.Point]::new(0.5, 0.5)
        $tg = [Windows.Media.TransformGroup]::new(); [void]$tg.Children.Add([Windows.Media.RotateTransform]::new(90)); [void]$tg.Children.Add([Windows.Media.ScaleTransform]::new(1.05, 1.05)); $e.RenderTransform = $tg
    }
    $key = Get-SkinImage 'inputoverlay-key'
    $tc = (Get-IniColor 'InputOverlayText' ([Windows.Media.Colors]::Black)).ToString()
    $n = 0
    foreach ($label in 'K1', 'K2', 'M1', 'M2') {
        $ky = 66 + $n * 23; $n++
        if ($key) { [void](Add-PreviewImage $key $x $ky $k) }
        $t = Add-PvText $label ($x - 10) ($ky - 7) 9 $(if ($key) { $tc } else { '#A79FB3' }); $t.Width = 20; $t.TextAlignment = 'Center'
    }
}

function Show-PvNumbers {
    foreach ($n in 1..3) { Show-PvCircle (50 + ($n - 1) * 100) 50 0.5 $n }
    $map = @{ ',' = 'score-comma'; '.' = 'score-dot'; '%' = 'score-percent'; 'x' = 'score-x' }
    foreach ($line in @(@{ T = '12,345,678'; X = 14; Y = 122 }, @{ T = '321x'; X = 14; Y = 162 }, @{ T = '98.76%'; X = 175; Y = 162 })) {
        $x = $line.X
        foreach ($ch in $line.T.ToCharArray()) {
            $g = if ($map.ContainsKey([string]$ch)) { $map[[string]$ch] } else { "score-$ch" }
            $i = Get-SkinImage $g
            if (-not $i) { [void](Add-PvText 'score numbers: osu! default' $line.X ($line.Y - 8)); break }
            $w = $i.Bmp.PixelWidth * $i.Scale * 0.5
            [void](Add-PreviewImage $i ($x + $w / 2) $line.Y 0.5); $x += $w
        }
    }
}

# ---------- play mode: hover the preview to play your skin like osu! ----------
# timing: approach rate from the Play pace slider (default 5 = 1200 ms), overall difficulty 5 (300 / 100 / 50 windows)
$G_PREEMPT = 1200.0; $G_FADEIN = 800.0; $G_W300 = 50; $G_W100 = 100; $G_W50 = 150; $G_WMISS = 400
$G_GAP = 750.0; $G_SLIDE = 900.0   # time between circles, slider length in time; both follow the pace

# osu!'s approach rate formulas: how long a circle shows before it must be hit, and how long it fades in
function Set-GPace([double]$ar) {
    $script:G_PREEMPT = if ($ar -lt 5) { 1200 + 600 * (5 - $ar) / 5 } else { 1200 - 750 * ($ar - 5) / 5 }
    $script:G_FADEIN = if ($ar -lt 5) { 800 + 400 * (5 - $ar) / 5 } else { 800 - 500 * ($ar - 5) / 5 }
    $script:G_GAP = $script:G_PREEMPT * 0.625; $script:G_SLIDE = $script:G_PREEMPT * 0.75
}
$G_K = 0.6          # standard-size pixels -> preview pixels for circles and the cursor
$script:g = $null; $script:gAssets = $null

# a few preloaded players per sound, so fast hits don't cut each other off
function New-FxPool($key, [int]$n = 3, [switch]$Loop) {
    $f = @(Get-Current $key) | Select-Object -First 1
    if (-not $f -or ([IO.FileInfo]$f).Length -lt 100) { return , @() }   # osu! default (can't play here) or None
    $tmp = Join-Path (New-WorkDir) ('fx' + [IO.Path]::GetExtension($f)); [IO.File]::Copy($f, $tmp, $true)
    $src = [uri]$tmp
    , @(for ($i = 0; $i -lt $n; $i++) {
            $p = [Windows.Media.Playback.MediaPlayer]::new(); $p.Volume = $player.Volume; $p.IsLoopingEnabled = [bool]$Loop
            $p.Source = [Windows.Media.Core.MediaSource]::CreateFromUri($src); $p
        })
}

function Play-Fx($name) {
    $g = $script:g; $pool = $g.Fx[$name]
    if (-not $pool -or -not $pool.Count) { return }
    $i = ([int]$g.FxI[$name] + 1) % $pool.Count; $g.FxI[$name] = $i
    $pool[$i].PlaybackSession.Position = [TimeSpan]::Zero; $pool[$i].Play()
}

function Set-GSlide($on) {
    $g = $script:g
    if ($g.Sliding -eq $on) { return }
    $g.Sliding = $on; $pool = $g.Fx['slide']
    if ($pool -and $pool.Count) { if ($on) { $pool[0].Play() } else { $pool[0].Pause() } }
}

function Get-GTinted($img, $color) { if ($img) { @{ Bmp = (Get-Tinted $img.Bmp $color -Multiply); Scale = $img.Scale } } }

# an image element centred by Move-GEl, scaled from its centre
function New-GEl($img, $k, [int]$z) {
    $e = Add-PreviewImage $img -1000 -1000 $k
    $e.RenderTransformOrigin = [Windows.Point]::new(0.5, 0.5); $e.RenderTransform = [Windows.Media.ScaleTransform]::new(1, 1)
    [Windows.Controls.Panel]::SetZIndex($e, $z); $e
}

function New-GRing($d, $fill, $stroke, $thick, [int]$z) {
    $e = [Windows.Shapes.Ellipse]::new(); $e.Width = $d; $e.Height = $d; $e.Fill = $fill; $e.Stroke = $stroke; $e.StrokeThickness = $thick
    $e.RenderTransformOrigin = [Windows.Point]::new(0.5, 0.5); $e.RenderTransform = [Windows.Media.ScaleTransform]::new(1, 1)
    [Windows.Controls.Panel]::SetZIndex($e, $z); [void]$Preview.Children.Add($e); $e
}

function Move-GEl($e, $x, $y) { [Windows.Controls.Canvas]::SetLeft($e, $x - $e.Width / 2); [Windows.Controls.Canvas]::SetTop($e, $y - $e.Height / 2) }
function Set-GScale($e, $s) { $e.RenderTransform.ScaleX = $s; $e.RenderTransform.ScaleY = $s }

# the visible part of the preview, in scene coordinates (follows zoom and position)
function Get-GArea {
    $a = $PvBox.TranslatePoint([Windows.Point]::new(0, 0), $Preview)
    $b = $PvBox.TranslatePoint([Windows.Point]::new($PvBox.ActualWidth, $PvBox.ActualHeight), $Preview)
    @{ L = $a.X; T = $a.Y; R = $b.X; B = $b.Y }
}

# the skin's images for play mode, loaded once and reused until the skin changes (so hovering stays instant)
function Get-GAssets {
    $sig = "$($script:baseDir)|" + (($script:over.Keys | Sort-Object | ForEach-Object { "$_=$($script:over[$_].Files -join ',')" }) -join ';') + '|' + ($script:ini -join "`n")
    if ($script:gAssets -and $script:gAssets.Sig -eq $sig) { return $script:gAssets }
    $img = @{}; $hidden = @{}
    foreach ($n in 'followpoint', 'hitcircle', 'hitcircleoverlay', 'approachcircle', 'sliderstartcircle', 'sliderstartcircleoverlay', 'sliderfollowcircle', 'sliderscorepoint', 'sliderb0',
        'cursor', 'cursortrail', 'cursormiddle', 'hit300', 'hit100', 'hit50', 'hit0', 'default-1', 'default-2', 'default-3', 'default-4',
        'score-x', 'score-percent', 'score-dot', 'score-0', 'score-1', 'score-2', 'score-3', 'score-4', 'score-5', 'score-6', 'score-7', 'score-8', 'score-9') {
        $img[$n] = Get-SkinImage $n
        $hidden[$n] = -not $img[$n] -and (@(Get-Current $n).Count -or @(Get-Current "$n-0").Count)   # set to None: show nothing, not a stand-in
    }
    $img['sliderb'] = Get-SkinImage 'sliderb'; if (-not $img['sliderb']) { $img['sliderb'] = $img['sliderb0'] }
    $cols = @(foreach ($i in 1..8) { $c = Get-IniColor "Combo$i" $null; if ($null -ne $c) { $c } })
    if (-not $cols.Count) { $cols = @(Get-Combo1) }
    $tint = @(foreach ($c in $cols) {
            @{ C = $c; Hc = (Get-GTinted $img['hitcircle'] $c); Sc = (Get-GTinted $img['sliderstartcircle'] $c); Ap = (Get-GTinted $img['approachcircle'] $c)
                Track = [Windows.Media.Color]::FromRgb([byte]($c.R * 0.55), [byte]($c.G * 0.55), [byte]($c.B * 0.55)) }
        })
    if ($script:gAssets) { foreach ($pool in $script:gAssets.Fx.Values) { foreach ($p in $pool) { $p.Dispose() } } }   # the skin changed: drop the old sound players
    $fx = @{ hit = (New-FxPool 'normal-hitnormal' 4); tick = (New-FxPool 'normal-slidertick' 2); break = (New-FxPool 'combobreak' 1); slide = (New-FxPool 'normal-sliderslide' 1 -Loop) }
    $script:gAssets = @{ Sig = $sig; Img = $img; Hidden = $hidden; Tint = $tint; Fx = $fx
        Border = (Get-IniColor 'SliderBorder' ([Windows.Media.Colors]::White)); TrackOverride = (Get-IniColor 'SliderTrackOverride' $null) }
    $script:gAssets
}

function Start-Game {
    if ($script:g) { return }
    Set-GPace $PaceSlider.Value
    Stop-PreviewAnim; $Preview.Children.Clear(); $script:apScale = $null
    $sk = $script:selKey; $grp = Get-ViewGroup
    $as = Get-GAssets; $img = $as.Img
    $g = @{
        Sw = [Diagnostics.Stopwatch]::StartNew(); Rnd = [Random]::new()
        Slider = [bool]($sk -and ($CATALOG[$grp] -contains $sk) -and $sk -match '^slider|^reversearrow')
        Img = $img; Hidden = $as.Hidden; Tint = $as.Tint; Ci = -1; Seq = 0; Num = 0; NextT = $G_PREEMPT + 300; PrevX = $null; PrevY = $null
        Border = $as.Border; TrackOverride = $as.TrackOverride; LastStep = -100.0
        Objs = [Collections.Generic.List[object]]::new(); Judges = [Collections.Generic.List[object]]::new()
        Held = [Collections.Generic.HashSet[string]]::new(); Mx = -1000.0; My = -1000.0
        Combo = 0; N300 = 0; N100 = 0; N50 = 0; NMiss = 0; Hud = @(); HudKey = ''
        FxI = @{}; Sliding = $false
        Expand = (Get-Ini 'CursorExpand') -ne '0'; Rotate = (Get-Ini 'CursorRotate') -ne '0'; Centre = (Get-Ini 'CursorCentre') -ne '0'
        CurScale = 1.0; Angle = 0.0; LastMs = 0.0; Hist = [Collections.Generic.List[object]]::new()
        Status = $Status.Text; Tip = $PvBox.ToolTip
    }
    $g.Fx = $as.Fx
    $script:g = $g

    # cursor: trail below, cursor, cursormiddle on top
    $k = $G_K
    $g.Trail = @(if ($img['cursortrail']) { for ($i = 0; $i -lt 12; $i++) { $e = New-GEl $img['cursortrail'] $k 990; $e.Opacity = 0; $e } })
    if ($img['cursor']) { $g.Cur = New-GEl $img['cursor'] $k 1000 }
    else { $g.Cur = New-GRing 22 (B '#40FFD34E') (B '#FFD34E') 4 1000 }   # stand-in for osu!'s default cursor
    $g.CurS = [Windows.Media.ScaleTransform]::new(1, 1); $g.CurR = [Windows.Media.RotateTransform]::new(0)
    $tg = [Windows.Media.TransformGroup]::new(); [void]$tg.Children.Add($g.CurS); [void]$tg.Children.Add($g.CurR); $g.Cur.RenderTransform = $tg
    $g.Mid = if ($img['cursormiddle']) { New-GEl $img['cursormiddle'] $k 1001 }

    $PvBox.Cursor = 'None'; $PvBox.ToolTip = $null; [void]$win.Focus()   # Z / X go to the game, not a text box
    $Status.Text = "Play mode: hit the circles with left / right click or Z / X$(if ($g.Slider) { ', then hold and follow the slider ball' }). Move the mouse out to stop."
    [Windows.Media.CompositionTarget]::add_Rendering($script:gFrame)
}

function Stop-Game {
    $g = $script:g; if (-not $g) { return }
    $script:g = $null
    [Windows.Media.CompositionTarget]::remove_Rendering($script:gFrame)
    $slide = $g.Fx['slide']; if ($slide -and $slide.Count) { $slide[0].Pause() }   # the sound players stay loaded for the next hover
    $PvBox.Cursor = 'Hand'; $PvBox.ToolTip = $g.Tip; $Status.Text = $g.Status
    Update-Preview
}

function New-GObject([double]$t) {
    $g = $script:g; $k = $G_K; $r = 59 * $k
    $a = Get-GArea; $pad = $r + 8
    $l = $a.L + $pad; $rt = [math]::Max($l + 1, $a.R - $pad); $tp = $a.T + $pad; $bt = [math]::Max($tp + 1, $a.B - $pad - 12)   # room for the combo counter
    $px = if ($null -ne $g.PrevX) { $g.PrevX } else { ($l + $rt) / 2 }; $py = if ($null -ne $g.PrevY) { $g.PrevY } else { ($tp + $bt) / 2 }
    # jump 60-130 px from the previous object, like a map's flow
    for ($try = 0; $try -lt 15; $try++) {
        $ang = $g.Rnd.NextDouble() * 2 * [math]::PI; $d = 60 + $g.Rnd.NextDouble() * 70
        $x = $px + [math]::Cos($ang) * $d; $y = $py + [math]::Sin($ang) * $d
        if ($x -ge $l -and $x -le $rt -and $y -ge $tp -and $y -le $bt) { break }
    }
    $x = [math]::Min($rt, [math]::Max($l, $x)); $y = [math]::Min($bt, [math]::Max($tp, $y))
    if ($g.Seq % 4 -eq 0) { $g.Ci = ($g.Ci + 1) % $g.Tint.Count; $g.Num = 0 }   # new combo every 4 objects
    $g.Num++; $g.Seq++
    $tc = $g.Tint[$g.Ci]; $z = 800 - ($g.Seq % 150) * 4   # earlier objects on top, like osu!
    $o = @{ T = $t; X = $x; Y = $y; X2 = $x; Y2 = $y; R = $r; State = 'wait'; Type = 'circle'
        Els = [Collections.Generic.List[object]]::new(); All = [Collections.Generic.List[object]]::new(); Head = [Collections.Generic.List[object]]::new()
        Body = [Collections.Generic.List[object]]::new(); Fp = [Collections.Generic.List[object]]::new() }

    # guide line from the previous object, within a combo only; each point fades in and out on its way, with osu!'s timing
    if ($g.Num -gt 1 -and -not $g.Hidden['followpoint']) {
        $dx = $x - $px; $dy = $y - $py; $dist = [math]::Sqrt($dx * $dx + $dy * $dy); $deg = [math]::Atan2($dy, $dx) * 180 / [math]::PI
        foreach ($d in Get-FollowSteps $dist $k) {
            $f = $d / $dist; $e = Add-FollowPoint $g.Img['followpoint'] ($px + $dx * $f) ($py + $dy * $f) $deg $k
            $e.Opacity = 0; [Windows.Controls.Panel]::SetZIndex($e, 100); $o.All.Add($e)
            $at = $g.PrevEnd + $f * ($t - $g.PrevEnd); $o.Fp.Add(@{ E = $e; In = $at - 800 * [math]::Min(1.0, $G_PREEMPT / 450); Out = $at })
        }
    }

    if ($g.Slider) {
        $len = 115
        for ($try = 0; $try -lt 20; $try++) {
            $ang = $g.Rnd.NextDouble() * 2 * [math]::PI
            $x2 = $x + [math]::Cos($ang) * $len; $y2 = $y + [math]::Sin($ang) * $len
            if ($x2 -ge $l -and $x2 -le $rt -and $y2 -ge $tp -and $y2 -le $bt) { break }
        }
        $o.X2 = [math]::Min($rt, [math]::Max($l, $x2)); $o.Y2 = [math]::Min($bt, [math]::Max($tp, $y2))
        $o.Type = 'slider'; $o.D = $G_SLIDE; $o.Parts = 0; $o.TickDone = $false; $o.Track = $false; $o.Ended = $false
        $track = if ($null -ne $g.TrackOverride) { $g.TrackOverride } else { $tc.Track }
        foreach ($b in @(@{ C = $g.Border; W = 118 * $k }, @{ C = $track; W = 104 * $k })) {   # body: osu! draws it from these colours
            $ln = [Windows.Shapes.Line]::new(); $ln.X1 = $x; $ln.Y1 = $y; $ln.X2 = $o.X2; $ln.Y2 = $o.Y2
            $ln.Stroke = New-Brush $b.C; $ln.StrokeThickness = $b.W; $ln.StrokeStartLineCap = 'Round'; $ln.StrokeEndLineCap = 'Round'; $ln.Opacity = 0
            [Windows.Controls.Panel]::SetZIndex($ln, $z); [void]$Preview.Children.Add($ln); $o.Els.Add($ln); $o.Body.Add($ln); $o.All.Add($ln)
        }
        if ($g.Img['sliderscorepoint']) {
            $e = New-GEl $g.Img['sliderscorepoint'] $k ($z + 1); Move-GEl $e (($x + $o.X2) / 2) (($y + $o.Y2) / 2); $e.Opacity = 0
            $o.Tick = $e; $o.Els.Add($e); $o.Body.Add($e); $o.All.Add($e)
        }
        $o.Ball = if ($g.Img['sliderb']) { New-GEl $g.Img['sliderb'] $k ($z + 3) } elseif (-not $g.Hidden['sliderb0']) { New-GRing (100 * $k) (B '#55FFFFFF') (B '#FFFFFF') 3 ($z + 3) }
        $o.Follow = if ($g.Img['sliderfollowcircle']) { New-GEl $g.Img['sliderfollowcircle'] $k ($z + 3) }
                    elseif (-not $g.Hidden['sliderfollowcircle']) { New-GRing (240 * $k) $null (B '#CCFFFFFF') 3 ($z + 3) }
        foreach ($e in @($o.Ball, $o.Follow)) { if ($e) { $e.Opacity = 0; $o.All.Add($e) } }
    }

    # head: hit circle (or slider start circle), overlay, number
    $useSc = $g.Slider -and $tc.Sc
    $hc = if ($useSc) { $tc.Sc } else { $tc.Hc }
    if ($hc) { $o.Head.Add((New-GEl $hc $k ($z + 2))) }
    elseif (-not $g.Img['default-1'] -and -not $g.Hidden['hitcircle']) { $o.Head.Add((New-GRing (118 * $k) (New-Brush $tc.C) (B '#FFFFFF') (8 * $k) ($z + 2))) }
    $ov = if ($useSc) { $g.Img['sliderstartcircleoverlay'] } else { $g.Img['hitcircleoverlay'] }
    if ($ov) { $o.Head.Add((New-GEl $ov $k ($z + 2))) }
    $ni = $g.Img["default-$($g.Num)"]
    if ($ni) { $o.NumEl = New-GEl $ni ($k * 0.8) ($z + 2); $o.Head.Add($o.NumEl) }   # osu! draws numbers at 0.8 scale
    foreach ($e in $o.Head) { Move-GEl $e $x $y; $e.Opacity = 0; $o.Els.Add($e); $o.All.Add($e) }
    if ($tc.Ap) { $o.Ap = New-GEl $tc.Ap $k 900; Move-GEl $o.Ap $x $y; $o.Ap.Opacity = 0; $o.All.Add($o.Ap) }

    $g.Objs.Add($o)
    $g.PrevX = $o.X2; $g.PrevY = $o.Y2; $g.PrevEnd = $t + $(if ($g.Slider) { $o.D } else { 0 })
    $g.NextT = $t + $(if ($g.Slider) { $o.D + $G_GAP * 0.85 } else { $G_GAP })
}

function Add-GJudge($res, $x, $y) {
    $g = $script:g; $name = "hit$res"
    if ($g.Hidden[$name]) { return }   # this skin hides it
    if ($g.Img[$name]) { $e = New-GEl $g.Img[$name] $G_K 950 }
    else {
        $e = New-Text $(if ($res) { "$res" } else { 'miss' }) 15 $(switch ($res) { 300 { '#66CCFF' } 100 { '#88DD66' } 50 { '#FFCC55' } default { '#FF5566' } }) 'Bold'
        $e.Width = 60; $e.Height = 22; $e.TextAlignment = 'Center'
        $e.RenderTransformOrigin = [Windows.Point]::new(0.5, 0.5); $e.RenderTransform = [Windows.Media.ScaleTransform]::new(1, 1)
        [Windows.Controls.Panel]::SetZIndex($e, 950); [void]$Preview.Children.Add($e)
    }
    Move-GEl $e $x $y
    $g.Judges.Add(@{ E = $e; At = $g.Sw.Elapsed.TotalMilliseconds; X = $x; Y = $y; Miss = -not $res })
}

function Add-GResult($res, $x, $y) {
    $g = $script:g
    switch ($res) { 300 { $g.N300++ } 100 { $g.N100++ } 50 { $g.N50++ } default { $g.NMiss++ } }
    Add-GJudge $res $x $y
}

function Break-GCombo { if ($script:g.Combo -ge 20) { Play-Fx 'break' }; $script:g.Combo = 0 }   # osu! plays combobreak from 20 combo

# a circle (or slider head) is clicked or runs out of time
function Judge-GHead($o, $now, $res) {
    $g = $script:g
    $o.State = 'done'; $o.At = $now; $o.HeadHit = [bool]$res
    foreach ($e in @($o.Ap, $o.NumEl)) { if ($e) { $Preview.Children.Remove($e) } }   # numbers vanish at once: that's what makes instafade work
    if ($o.Type -eq 'slider') {
        if ($res) { $o.Parts++; $g.Combo++; Play-Fx 'hit' } else { Break-GCombo }
    } else {
        Add-GResult $res $o.X $o.Y
        if ($res) { $g.Combo++; Play-Fx 'hit' } else { Break-GCombo }
    }
}

function Press-Game($src) {
    $g = $script:g
    if (-not $g -or -not $g.Held.Add($src)) { return }
    $now = $g.Sw.Elapsed.TotalMilliseconds
    $m = [Windows.Input.Mouse]::GetPosition($Preview)
    $o = $null; foreach ($c in $g.Objs) { if ($c.State -eq 'wait') { $o = $c; break } }   # only the next object can be hit (notelock)
    if (-not $o) { return }
    $dt = $now - $o.T
    if ($dt -lt - $G_WMISS) { return }   # far too early: ignored, like osu!
    if ([math]::Sqrt(($m.X - $o.X) * ($m.X - $o.X) + ($m.Y - $o.Y) * ($m.Y - $o.Y)) -gt $o.R) { return }
    $abs = [math]::Abs($dt)
    $res = if ($dt -lt - $G_W50) { 0 } elseif ($abs -le $G_W300) { 300 } elseif ($abs -le $G_W100) { 100 } elseif ($abs -le $G_W50) { 50 } else { 0 }
    Judge-GHead $o $now $res
}

function Release-Game($src) { if ($script:g) { [void]$script:g.Held.Remove($src) } }

# moves one object along; $true when it's finished and can go
function Update-GObject($o, $now) {
    $g = $script:g
    $dt = $now - $o.T
    foreach ($p in $o.Fp) { $p.E.Opacity = [math]::Max(0.0, [math]::Min(1.0, [math]::Min(($now - $p.In) / 400, 1 - ($now - $p.Out) / 400))) }
    if ($o.State -eq 'wait') {
        $fade = [math]::Min(1.0, [math]::Max(0.0, ($now - ($o.T - $G_PREEMPT)) / $G_FADEIN))
        foreach ($e in $o.Els) { $e.Opacity = $fade }
        if ($o.Ap) { $o.Ap.Opacity = $fade * 0.9; Set-GScale $o.Ap (1 + 3 * [math]::Max(0.0, - $dt) / $G_PREEMPT) }   # 4x down to 1x
        if ($dt -gt $G_W50) { Judge-GHead $o $now 0 }   # too late
    }
    if ($o.State -eq 'done') {
        $p = ($now - $o.At) / $(if ($o.HeadHit) { 240 } else { 120 })   # hit: grow and fade; miss: quick fade
        if ($p -le 1.2) { foreach ($e in $o.Head) { $e.Opacity = [math]::Max(0.0, 1 - $p); if ($o.HeadHit) { Set-GScale $e (1 + 0.4 * [math]::Min(1.0, $p)) } } }
        if ($o.Type -eq 'circle') { return $p -ge 1 }
    }
    if ($o.Type -ne 'slider') { return $false }

    $sp = $dt / $o.D
    if ($sp -ge 0 -and -not $o.Ended) {
        $s1 = [math]::Min(1.0, $sp)
        $bx = $o.X + ($o.X2 - $o.X) * $s1; $by = $o.Y + ($o.Y2 - $o.Y) * $s1
        $dist = [math]::Sqrt(($g.Mx - $bx) * ($g.Mx - $bx) + ($g.My - $by) * ($g.My - $by))
        $o.Track = $g.Held.Count -gt 0 -and $dist -le $(if ($o.Track) { 2.4 * $o.R } else { $o.R })   # once on, the follow circle gives room
        if ($o.Ball) { Move-GEl $o.Ball $bx $by; $o.Ball.Opacity = 1 }
        if ($o.Follow) { Move-GEl $o.Follow $bx $by; $o.Follow.Opacity = $(if ($o.Track) { 1 } else { 0 }) }
        Set-GSlide $o.Track
        if (-not $o.TickDone -and $sp -ge 0.5) {
            $o.TickDone = $true; if ($o.Tick) { $o.Tick.Opacity = 0 }
            if ($o.Track) { $o.Parts++; $g.Combo++; Play-Fx 'tick' } else { Break-GCombo }   # slider break
        }
        if ($sp -ge 1) {
            $o.Ended = $true; $o.EndAt = $now; Set-GSlide $false
            if ($o.Track) { $o.Parts++; $g.Combo++; Play-Fx 'hit' }
            Add-GResult $(switch ($o.Parts) { 3 { 300 } 2 { 100 } 1 { 50 } default { 0 } }) $o.X2 $o.Y2   # head, tick, end
            foreach ($e in @($o.Ball, $o.Follow)) { if ($e) { $e.Opacity = 0 } }
        }
    }
    if ($o.Ended) {
        $p = ($now - $o.EndAt) / 200
        foreach ($e in $o.Body) { $e.Opacity = [math]::Max(0.0, 1 - $p) }
        return $p -ge 1
    }
    $false
}

# score digits from the skin, or plain text when it has none
function New-GScore($text, $x, $y, [switch]$Right, [switch]$Bottom) {
    $g = $script:g; $k = 0.42; $map = @{ '.' = 'score-dot'; '%' = 'score-percent'; 'x' = 'score-x' }
    $glyphs = @(foreach ($ch in $text.ToCharArray()) { $n = if ($map.ContainsKey([string]$ch)) { $map[[string]$ch] } else { "score-$ch" }; $g.Img[$n] })
    if (@($glyphs | Where-Object { -not $_ }).Count) {
        $t = New-Text $text 12 '#F2EEF6' 'SemiBold'; $t.Measure([Windows.Size]::new([double]::PositiveInfinity, [double]::PositiveInfinity))
        [Windows.Controls.Canvas]::SetLeft($t, $(if ($Right) { $x - $t.DesiredSize.Width } else { $x }))
        [Windows.Controls.Canvas]::SetTop($t, $(if ($Bottom) { $y - $t.DesiredSize.Height } else { $y }))
        [Windows.Controls.Panel]::SetZIndex($t, 940); [void]$Preview.Children.Add($t); return $t
    }
    $w = 0; foreach ($i in $glyphs) { $w += $i.Bmp.PixelWidth * $i.Scale * $k }
    $cx = if ($Right) { $x - $w } else { $x }
    foreach ($i in $glyphs) {   # one element per glyph, collected by the caller
        $gw = $i.Bmp.PixelWidth * $i.Scale * $k; $gh = $i.Bmp.PixelHeight * $i.Scale * $k
        $e = Add-PreviewImage $i ($cx + $gw / 2) $(if ($Bottom) { $y - $gh / 2 } else { $y + $gh / 2 }) $k
        [Windows.Controls.Panel]::SetZIndex($e, 940); $cx += $gw; $e
    }
}

function Update-GHud {
    $g = $script:g
    $n = $g.N300 + $g.N100 + $g.N50 + $g.NMiss
    $acc = if ($n) { 100.0 * (300 * $g.N300 + 100 * $g.N100 + 50 * $g.N50) / (300 * $n) } else { 100.0 }
    $accT = $acc.ToString('0.00', [Globalization.CultureInfo]::InvariantCulture) + '%'
    $a = Get-GArea
    $key = "$($g.Combo)|$accT|$([int]$a.L)|$([int]$a.T)|$([int]$a.R)|$([int]$a.B)"
    if ($key -eq $g.HudKey) { return }
    $g.HudKey = $key
    foreach ($e in $g.Hud) { $Preview.Children.Remove($e) }
    $g.Hud = @(New-GScore "$($g.Combo)x" ($a.L + 6) ($a.B - 4) -Bottom) + @(New-GScore $accT ($a.R - 6) ($a.T + 4) -Right)
}

function Update-GCursor($now) {
    $g = $script:g; $x = $g.Mx; $y = $g.My
    $target = if ($g.Expand -and $g.Held.Count) { 1.3 } else { 1.0 }
    $g.CurScale += ($target - $g.CurScale) * 0.4
    if ($g.Rotate) { $g.Angle = ($g.Angle + ($now - $g.LastMs) * 0.03) % 360 }   # ponytail: ~12 s per turn, roughly stable's spin
    $g.LastMs = $now
    $off = if ($g.Centre) { 0 } else { $g.Cur.Width / 2 }   # CursorCentre: 0 puts the image's top-left on the pointer
    Move-GEl $g.Cur ($x + $off) ($y + $off); $g.CurS.ScaleX = $g.CurScale; $g.CurS.ScaleY = $g.CurScale; $g.CurR.Angle = $g.Angle
    if ($g.Mid) { Move-GEl $g.Mid ($x + $off) ($y + $off) }
    if (-not $g.Trail.Count) { return }
    $g.Hist.Insert(0, [double[]]@($x, $y, $now))
    if ($g.Hist.Count -gt $g.Trail.Count) { $g.Hist.RemoveAt($g.Hist.Count - 1) }
    for ($i = 0; $i -lt $g.Trail.Count; $i++) {
        $e = $g.Trail[$i]
        if ($i -ge $g.Hist.Count) { $e.Opacity = 0; continue }
        $h = $g.Hist[$i]; Move-GEl $e ($h[0] + $off) ($h[1] + $off)
        $e.Opacity = [math]::Max(0.0, 1 - ($now - $h[2]) / 160) * 0.85
    }
}

# one frame (about 60 per second, only while the mouse is over the preview)
function Step-Game {
    $g = $script:g; if (-not $g) { return }
    $now = $g.Sw.Elapsed.TotalMilliseconds
    if ($now - $g.LastStep -lt 15) { return }   # at most ~60 frames a second, even on 144 / 240 Hz screens
    $g.LastStep = $now
    $m = [Windows.Input.Mouse]::GetPosition($Preview); $g.Mx = $m.X; $g.My = $m.Y
    while ($now -ge $g.NextT - $G_PREEMPT) { New-GObject $g.NextT }
    for ($i = $g.Objs.Count - 1; $i -ge 0; $i--) {
        $o = $g.Objs[$i]
        if (Update-GObject $o $now) { foreach ($e in $o.All) { $Preview.Children.Remove($e) }; $g.Objs.RemoveAt($i) }
    }
    for ($i = $g.Judges.Count - 1; $i -ge 0; $i--) {
        $j = $g.Judges[$i]; $age = $now - $j.At
        if ($age -ge 600) { $Preview.Children.Remove($j.E); $g.Judges.RemoveAt($i); continue }
        if ($j.Miss) { Move-GEl $j.E $j.X ($j.Y + $age * 0.03) }   # misses drop a little
        else { Set-GScale $j.E $(if ($age -lt 100) { 0.7 + 0.3 * $age / 100 } else { 1 }) }   # others pop in
        $j.E.Opacity = if ($age -gt 400) { 1 - ($age - 400) / 200 } else { 1 }
    }
    Update-GHud
    Update-GCursor $now
}

# redraws the preview for what you're looking at: the selected group (and element); the approach circle animates only while the window is active
function Update-Preview {
    if ($script:g) { return }   # play mode owns the preview while the mouse is over it
    $Preview.Children.Clear(); $script:apScale = $null
    $sk = $script:selKey
    $g = Get-ViewGroup
    if ($sk -and -not ($CATALOG[$g] -contains $sk)) { $sk = $null }   # the selection belongs to another group
    switch ($g) {
        'Cursor' { Show-PvCursor 165 100 1.1 -16 -9 }
        'Judgements' {
            $js = 'hit300', 'hit100', 'hit50', 'hit0'
            if ($sk -like 'hit300?') { $js[0] = $sk } elseif ($sk -eq 'hit100k') { $js[1] = $sk }   # show the variant you picked
            for ($n = 0; $n -lt 4; $n++) { Add-PvFit $js[$n] (40 + $n * 73) 95 68 90 0.6 }
        }
        'Numbers' { Show-PvNumbers }
        'Interface' {
            if (-not $sk -or $sk -like 'scorebar-*' -or $sk -like 'inputoverlay-*') { Show-PvHud }
            else { Add-PvFit $sk 150 95 290 180 }
        }
        default {
            if ($sk -match '^slider|^reversearrow') { Show-PvSlider }
            else { Show-PvCircles }
        }
    }
}

function Start-PreviewAnim {
    if (-not $script:apScale) { return }
    $a = [Windows.Media.Animation.DoubleAnimation]::new(3.0, 1.0, [Windows.Duration]::new([TimeSpan]::FromMilliseconds(900)))
    $a.RepeatBehavior = [Windows.Media.Animation.RepeatBehavior]::Forever
    $script:apScale.BeginAnimation([Windows.Media.ScaleTransform]::ScaleXProperty, $a)
    $script:apScale.BeginAnimation([Windows.Media.ScaleTransform]::ScaleYProperty, $a)
}

function Stop-PreviewAnim {
    if (-not $script:apScale) { return }
    $script:apScale.BeginAnimation([Windows.Media.ScaleTransform]::ScaleXProperty, $null)
    $script:apScale.BeginAnimation([Windows.Media.ScaleTransform]::ScaleYProperty, $null)
}

function Invoke-Tint {
    $keys = @($script:selKeys | Where-Object { -not (Test-Sound $_) })
    if (-not $keys.Count) { $Status.Text = 'Select an image element in the Elements tab first.'; return }
    $n = 0
    foreach ($k in $keys) {
        $all = @(Get-Current $k); $f = Get-Thumb $all
        if (-not $f) { continue }
        $out = Get-Tinted (Read-Bitmap $f) (Get-Col $TintColor) $TintStrength.Value
        $TintPrev.Source = $out
        $files = if (@(Get-Frames $all $k).Count) {   # animation: recolor every frame
            $dir = New-WorkDir
            foreach ($x in $all) { $p = Join-Path $dir ([IO.Path]::GetFileName($x)); Save-Png (Get-Tinted (Read-Bitmap $x) (Get-Col $TintColor) $TintStrength.Value) $p; $p }
        } elseif ($f -like '*@2x.png') { Save-Pair $out $k } else { $p = Join-Path (New-WorkDir) "$k.png"; Save-Png $out $p; @($p) }
        Set-Override $k $files 'recolored in Designer' -Quiet; $n++
    }
    if (-not $n) { $Status.Text = "$($keys -join ', ') isn't in this skin, so there is nothing to recolor. Pick or import it first."; return }
    Update-All
    $Status.Text = "Recolored $n element(s)."
}

function Get-SafeName { ($NewName.Text.Trim() -replace '[\\/:*?"<>|]', '_').TrimEnd('.') }

function Flush-UI { $win.Dispatcher.Invoke([action] {}, 'Render') }   # ponytail: copies run on the UI thread; flush so "Saving..." shows

function Save-NewSkin {
    $name = Get-SafeName
    if (-not $name) { $Status.Text = 'Type a name for the new skin first.'; return }
    $target = Join-Path $script:skinsRoot $name
    if ([IO.Directory]::Exists($target)) { $Status.Text = "A skin called '$name' already exists. Pick another name."; return }
    $Status.Text = 'Saving...'; Flush-UI
    Set-Ini 'General' 'Name' $name; Update-IniForm
    Build-Skin $target
    $Status.Text = "Saved '$name' to your Skins folder. Pick it in osu! options (restart osu! if it doesn't show)."
}

function Save-OverBase {
    if (-not $script:baseDir) { $Status.Text = 'Pick an installed base skin first (the blank template has nothing to overwrite).'; return }
    $name = [IO.Path]::GetFileName($script:baseDir)
    $ok = [Windows.MessageBox]::Show("Change '$name' itself?`n`nA backup zip is saved in the backups folder first.", 'Overwrite skin', 'YesNo', 'Warning')
    if ($ok -ne 'Yes') { return }
    $Status.Text = 'Backing up and saving...'; Flush-UI
    $bk = Join-Path $PSScriptRoot 'backups'; [void][IO.Directory]::CreateDirectory($bk)
    $zip = Join-Path $bk ("{0} {1:yyyyMMdd-HHmmss}.zip" -f ($name -replace '[\\/:*?"<>|]', '_'), (Get-Date))
    [IO.Compression.ZipFile]::CreateFromDirectory($script:baseDir, $zip)
    Build-Skin $script:baseDir -InPlace
    $script:over.Clear(); Set-Base $script:baseDir
    $Status.Text = "Updated '$name' (backup: backups\$([IO.Path]::GetFileName($zip))). In osu!, re-select the skin to reload it."
}

function Confirm-Delete($text) { [Windows.MessageBox]::Show($win, $text, 'Delete skin', 'YesNo', 'Warning', 'No') -eq 'Yes' }

# a skin from the list (its radio button), folder and all, to the Recycle Bin
function Remove-Skin($rb) {
    $dir = $rb.Tag; $name = [IO.Path]::GetFileName($dir); $isBase = $script:baseDir -eq $dir
    $text = "Delete the skin '$name'?`n`nThe whole folder moves to the Recycle Bin, so you can restore it from there. If osu! is using this skin, pick another one in osu! first."
    if ($isBase) { $text += "`n`nYou are editing this skin now. Skin studio will switch to Blank." }
    if (-not (Confirm-Delete $text)) { return }
    Stop-Sound
    # parts you already took from this skin stay in your new skin: keep a copy of their files
    $used = @($script:over.Values) + @(foreach ($s in $script:insta, $script:ownAp) { if ($s) { $s.Over.Values | ForEach-Object { $_.Was } } })
    foreach ($o in $used) {
        if (-not $o -or -not @($o.Files | Where-Object { $_.StartsWith("$dir\") }).Count) { continue }
        $work = New-WorkDir
        $o.Files = @(foreach ($f in $o.Files) { $c = Join-Path $work ([IO.Path]::GetFileName($f)); [IO.File]::Copy($f, $c, $true); $c })
    }
    # AllDialogs: Windows itself warns when something is too big for the Recycle Bin and would be gone for good
    $err = $null
    try { [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteDirectory($dir, 'AllDialogs', 'SendToRecycleBin') } catch { $err = $_.Exception.GetBaseException().Message }
    if ([IO.Directory]::Exists($dir)) { $Status.Text = "'$name' was not deleted. $err"; return }
    $script:skinDirs = @($script:skinDirs | Where-Object { $_.FullName -ne $dir })
    $SkinList.Children.Remove($rb); $SkinCount.Text = "YOUR SKINS ($($script:skinDirs.Count))"
    if ($isBase) { $blank.IsChecked = $true } else { Update-All }
    $Status.Text = "Moved '$name' to the Recycle Bin."
}

function Export-Osk {
    $name = Get-SafeName
    if (-not $name) { $Status.Text = 'Type a name for the skin first.'; return }
    $dlg = [Microsoft.Win32.SaveFileDialog]::new()
    $dlg.FileName = "$name.osk"; $dlg.Filter = 'osu! skin|*.osk'; $dlg.InitialDirectory = [Environment]::GetFolderPath('Desktop')
    if ($dlg.ShowDialog() -ne $true) { return }
    $Status.Text = 'Exporting...'; Flush-UI
    Set-Ini 'General' 'Name' $name; Update-IniForm
    $tmp = Join-Path (New-WorkDir) 'skin'
    Build-Skin $tmp
    if ([IO.File]::Exists($dlg.FileName)) { [IO.File]::Delete($dlg.FileName) }
    [IO.Compression.ZipFile]::CreateFromDirectory($tmp, $dlg.FileName)
    $Status.Text = "Exported $($dlg.FileName). Double-click it to import into osu!, or share it."
}

# ---------- AI theme (UI) ----------

$aiFile = Join-Path $PSScriptRoot 'ai.xml'    # provider, server, models and the API key (DPAPI-encrypted by Export-Clixml)

function Read-AiSettings {
    if (Test-Path -LiteralPath $aiFile) { try { return Import-Clixml -LiteralPath $aiFile } catch {} }
    @{ Provider = 'local'; Url = 'http://localhost:1234'; Models = @{ local = ''; claude = 'claude-opus-5-5' }; Key = $null }
}

function Save-AiSettings {
    $s = $script:ai
    $s.Provider = $script:aiProv; $s.Url = $AiUrl.Text.Trim().TrimEnd('/'); $s.Models[$script:aiProv] = $AiModel.Text.Trim()
    $s.Key = if ($AiKey.SecurePassword.Length) { $AiKey.SecurePassword } else { $null }
    $s | Export-Clixml -LiteralPath $aiFile
}

function Set-AiProvider {
    $new = if ($AiClaude.IsChecked) { 'claude' } else { 'local' }
    if ($script:aiProv -ne $new) { $script:ai.Models[$script:aiProv] = $AiModel.Text.Trim(); $script:aiProv = $new }
    $AiUrlRow.Visibility = if ($new -eq 'local') { 'Visible' } else { 'Collapsed' }
    $AiKeyRow.Visibility = if ($new -eq 'claude') { 'Visible' } else { 'Collapsed' }
    $AiModels.Items.Clear(); $AiModels.Visibility = 'Collapsed'; $AiModel.Text = $script:ai.Models[$new]
}

function New-AiRequest($method, $path, $body) {
    if ($script:aiProv -eq 'claude') {
        $key = [Net.NetworkCredential]::new('', $AiKey.SecurePassword).Password
        if (-not $key) { $key = $env:ANTHROPIC_API_KEY }
        if (-not $key) { throw 'Paste your Claude API key first (platform.claude.com, API keys).' }
        $r = [Net.Http.HttpRequestMessage]::new($method, "https://api.anthropic.com/v1/$path")
        $r.Headers.Add('x-api-key', $key); $r.Headers.Add('anthropic-version', '2026-10-21')
        if ($body.fallbacks) { $r.Headers.Add('anthropic-beta', 'server-side-fallback-2026-07-01') }
    } else {
        $r = [Net.Http.HttpRequestMessage]::new($method, "$($AiUrl.Text.Trim().TrimEnd('/'))/v1/$path")
    }
    if ($body) { $r.Content = [Net.Http.StringContent]::new(($body | ConvertTo-Json -Depth 6), [Text.Encoding]::UTF8, 'application/json') }
    $r
}

# one request at a time, polled by a timer so the window never freezes
function Send-Ai($req, $busy, $done) {
    if ($script:aiPending) { return }
    if (-not $script:http) { $script:http = [Net.Http.HttpClient]::new(); $script:http.Timeout = [TimeSpan]::FromMinutes(3) }
    $script:aiPending = @{ Task = $script:http.SendAsync($req); Done = $done }
    $AiGo.IsEnabled = $false; $AiRefresh.IsEnabled = $false; $Status.Text = $busy
    $aiTimer.Start()
}

function Watch-Ai {
    $p = $script:aiPending
    if (-not $p.Task.IsCompleted) { return }
    $aiTimer.Stop(); $script:aiPending = $null; $AiGo.IsEnabled = $true; $AiRefresh.IsEnabled = $true
    if ($p.Task.IsCanceled) { $Status.Text = 'The AI took longer than 3 minutes. Try a smaller or faster model.'; return }
    if ($p.Task.IsFaulted) {
        $Status.Text = "Couldn't reach the AI: $($p.Task.Exception.GetBaseException().Message)" +
            $(if ($script:aiProv -eq 'local') { ' Is LM Studio open with its server started?' })
        return
    }
    $res = $p.Task.Result
    $data = try { $res.Content.ReadAsStringAsync().Result | ConvertFrom-Json } catch { $null }
    if (-not $res.IsSuccessStatusCode) {
        $msg = if ($data.error.message) { $data.error.message } elseif ($data.error) { "$($data.error)" } else { $res.ReasonPhrase }
        $Status.Text = "AI error ($([int]$res.StatusCode)): $msg"; return
    }
    try { & $p.Done $data } catch { $Status.Text = "$($_.Exception.Message)" }
}

function Get-AiModels {
    Send-Ai (New-AiRequest ([Net.Http.HttpMethod]::Get) 'models?limit=100' $null) 'Loading models...' {
        param($d)
        $ids = @($d.data | ForEach-Object { $_.id })
        $AiModels.Items.Clear(); foreach ($i in $ids) { [void]$AiModels.Items.Add($i) }
        if ($ids.Count -and $ids -notcontains $AiModel.Text) { $AiModel.Text = $(if ($ids -contains 'claude-opus-5-5') { 'claude-opus-5-5' } else { $ids[0] }) }
        $AiModels.Visibility = if ($ids.Count -gt 1) { 'Visible' } else { 'Collapsed' }
        $Status.Text = if ($ids.Count) { "$($ids.Count) model(s) found." } else { 'No models found. In LM Studio, download and load a model first.' }
        Save-AiSettings
    }
}

function Invoke-AiTheme {
    $model = $AiModel.Text.Trim()
    if (-not $model) { $Status.Text = 'Pick a model first: click Load list.'; return }
    if (-not $AiPrompt.Text.Trim()) { $Status.Text = 'Describe the theme you want first, e.g. "sakura at dusk, soft pink".'; [void]$AiPrompt.Focus(); return }
    Save-AiSettings
    $user = "Theme: $($AiPrompt.Text.Trim())`nInstalled skins: " + (($script:skinDirs | ForEach-Object Name) -join ' | ')
    if ($script:aiProv -eq 'claude') {
        $body = @{ model = $model; max_tokens = 16000; system = $AI_SYSTEM; messages = @(@{ role = 'user'; content = $user }) }
        # if a safety check declines, the API retries on a suitable fallback model instead of failing
        if ($model -in 'claude-fable-5-2', 'claude-fable-5-1', 'claude-opus-5-5', 'claude-opus-5', 'claude-sonnet-5-5') { $body.fallbacks = 'default' }
        $script:aiRead = {
            param($d)
            if ($d.stop_reason -eq 'refusal') { throw 'The model declined this request. Try different wording.' }
            (@($d.content) | Where-Object { $_.type -eq 'text' } | ForEach-Object { $_.text }) -join ''
        }
        $req = New-AiRequest ([Net.Http.HttpMethod]::Post) 'messages' $body
    } else {
        $body = @{ model = $model; messages = @(@{ role = 'system'; content = $AI_SYSTEM }, @{ role = 'user'; content = $user }) }
        $script:aiRead = { param($d) $d.choices[0].message.content }
        $req = New-AiRequest ([Net.Http.HttpMethod]::Post) 'chat/completions' $body
    }
    Send-Ai $req "Asking $model for a theme... (local models can take a minute)" { param($d) Use-AiTheme (ConvertFrom-AiTheme (& $script:aiRead $d)) }
}

function Use-AiTheme($t) {
    $map = @{ cursor_fill = $CurFill; cursor_border = $CurBorder; circle_ring = $HcRing; approach = $HcApproach; number_fill = $NumFill; number_outline = $NumOutline }
    foreach ($k in $map.Keys) { if ($t[$k]) { Set-Swatch $map[$k] $t[$k] } }
    for ($i = 1; $i -le 8; $i++) { Set-Ini 'Colours' "Combo$i" $(if ($i -le $t.Combo.Count) { ConvertTo-Rgb $t.Combo[$i - 1] } else { '' }) }
    if ($t.slider_border) { Set-Ini 'Colours' 'SliderBorder' (ConvertTo-Rgb $t.slider_border) }
    if ($t.Name) { Set-Ini 'General' 'Name' $t.Name; $NewName.Text = $t.Name }
    Update-IniForm
    Invoke-CursorGen; Invoke-CircleGen; Invoke-NumberGen
    $note = ''
    $skin = $script:skinDirs | Where-Object { $_.Name -eq $t.SoundsFrom } | Select-Object -First 1
    if ($skin) { $old = $script:cat; $script:cat = 'Hitsounds'; Use-Group $skin; $script:cat = $old; $note = " Hitsounds from $($skin.Name)." }
    Update-All
    $Status.Text = "Theme '$($t.Name)' applied: combo colours, cursor, hit circles and numbers.$note Tweak anything, then save."
}

function Find-SkinsRoot {
    $saved = if (Test-Path -LiteralPath $settingsFile) { Get-Content -LiteralPath $settingsFile -TotalCount 1 }
    foreach ($p in $saved, (Join-Path (Split-Path $PSScriptRoot) 'Skins'), (Join-Path $env:LOCALAPPDATA 'osu!\Skins')) {
        if ($p -and (Test-Path -LiteralPath $p -PathType Container)) { return $p }
    }
    Select-SkinsFolder
}

# folder picker; the choice is remembered in settings.txt
function Select-SkinsFolder($start) {
    Add-Type -AssemblyName System.Windows.Forms
    $d = [Windows.Forms.FolderBrowserDialog]::new(); $d.Description = 'Choose your osu! Skins folder (the one that holds a folder per skin)'
    if ($start) { $d.SelectedPath = $start }
    if ($d.ShowDialog() -ne 'OK') { return $null }
    Set-Content -LiteralPath $settingsFile -Value $d.SelectedPath -Encoding UTF8
    $d.SelectedPath
}

# the skin list is built at startup, so switching folders restarts the app
function Switch-SkinsFolder {
    if ($script:over.Count -and [Windows.MessageBox]::Show('Switching the Skins folder restarts skin studio, and your unsaved changes will be lost. Continue?',
            'Skins folder', 'OKCancel', 'Warning') -ne 'OK') { return }
    $new = Select-SkinsFolder $script:skinsRoot
    if (-not $new -or $new -eq $script:skinsRoot) { return }
    Start-Process powershell -ArgumentList '-NoProfile', '-STA', '-ExecutionPolicy', 'Bypass', '-File', "`"$script:self`""
    $win.Close()
}

try {
    (Get-Process -Id $PID).PriorityClass = 'BelowNormal'
    $win = [Windows.Markup.XamlReader]::Parse($xaml)
    try { [void][Px]::SetCurrentProcessExplicitAppUserModelID('FirdausYudha.OsuSkinStudio') } catch {}   # must run before the window appears
    $iconFile = Join-Path $PSScriptRoot 'assets\icon.png'   # title bar and taskbar icon
    if ([IO.File]::Exists($iconFile)) { $win.Icon = [Windows.Media.Imaging.BitmapFrame]::Create([uri]$iconFile) }
    foreach ($n in 'TabPanel', 'SkinList', 'ElementsPanel', 'CatPanel', 'ElemList', 'IniPanel', 'IniForm', 'DesignPanel', 'SelTitle', 'ImportBtn', 'ResetBtn', 'CandList',
        'Status', 'NewName', 'SaveNew', 'Overwrite', 'ExportOsk', 'CurPrev', 'CurFill', 'CurBorder', 'CurSize', 'CurGlow', 'TrailMatch', 'TrailNone', 'TrailKeep', 'CurGo', 'HcInstafade', 'HcOwnAp', 'HideHp', 'ModuleBtn', 'BrowserBtn', 'SkinsDirBtn', 'StopSnd', 'ZoomOut', 'ZoomReset', 'ZoomIn', 'PvBox', 'PvGrip', 'PaceSlider', 'PaceText', 'LeftCol', 'LeftGap', 'LeftSplit', 'LeftPanel', 'SideBtn', 'RightCol', 'RightSplit', 'ElemSearch', 'CandSearch',
        'HcPrev', 'HcRing', 'HcApproach', 'HcWidth', 'HcGo', 'NumPrev', 'NumFont', 'NumFill', 'NumOutline', 'NumDefault', 'NumScore', 'NumGo',
        'TintTarget', 'TintPrev', 'TintColor', 'TintStrength', 'TintGo', 'Preview',
        'AiLocal', 'AiClaude', 'AiUrlRow', 'AiUrl', 'AiKeyRow', 'AiKey', 'AiRefresh', 'AiModel', 'AiModels', 'AiPrompt', 'AiGo',
        'StartList', 'SkinSearch', 'SkinCount') {
        Set-Variable -Name $n -Value $win.FindName($n)
    }
    $win.Dispatcher.Add_UnhandledException({ param($s, $e) $Status.Text = "Error: $($e.Exception.Message)"; $e.Handled = $true })

    $null = [Windows.Media.Playback.MediaPlayer, Windows.Media.Playback, ContentType = WindowsRuntime]
    $null = [Windows.Media.Core.MediaSource, Windows.Media.Core, ContentType = WindowsRuntime]
    $player = [Windows.Media.Playback.MediaPlayer]::new(); $player.Volume = 0.5

    $script:skinsRoot = Find-SkinsRoot
    if (-not $script:skinsRoot) { return }
    $script:skinDirs = @(Get-ChildItem -LiteralPath $script:skinsRoot -Directory | Sort-Object Name)
    $script:self = $PSCommandPath
    $SkinsDirBtn.ToolTip = "Skins folder: $($script:skinsRoot)`nClick to choose another one (e.g. osu! installed somewhere else)."
    $SkinsDirBtn.Add_Click({ Switch-SkinsFolder })

    foreach ($rb in $TabPanel.Children) {
        $rb.Add_Checked({
                param($s)
                foreach ($p in $ElementsPanel, $IniPanel, $DesignPanel) { $p.Visibility = if ($p.Name -eq $s.Tag) { 'Visible' } else { 'Collapsed' } }
            })
    }
    foreach ($c in $CATALOG.Keys) {
        $rb = [Windows.Controls.RadioButton]::new(); $rb.GroupName = 'cat'; $rb.Content = $c; $rb.Tag = $c
        $rb.IsChecked = $c -eq $script:cat
        $rb.Add_Checked({ param($s) $script:cat = $s.Tag; $script:view = 'cat'; Show-List; Update-Preview })
        $rb.Add_Click({ if ($ElemSearch.Text) { $ElemSearch.Text = '' } })   # a category click ends the search
        [void]$CatPanel.Children.Add($rb)
    }
    $miss = [Windows.Controls.RadioButton]::new(); $miss.GroupName = 'cat'; $miss.Margin = [Windows.Thickness]::new(14, 0, 6, 8)
    $miss.Content = 'Missing parts'; $miss.ToolTip = 'Elements this skin lacks, and images without an HD (@2x) version'
    $miss.Add_Checked({ $script:view = 'missing'; Show-List; Update-Preview })
    $miss.Add_Click({ if ($ElemSearch.Text) { $ElemSearch.Text = '' } }); $script:missRb = $miss
    [void]$CatPanel.Children.Add($miss)
    # "start fresh" choices: icon, title and a one-line explanation, in the same radio group as the skins
    $starter = $null; $blank = $null
    foreach ($o in @(@{ I = 0xE734; T = 'Starter template'; S = 'Generated cursor, circles, numbers'; Tag = 'starter' },
                     @{ I = 0xE7C3; T = 'Blank'; S = "Everything uses osu!'s default"; Tag = '' })) {
        $rb = [Windows.Controls.RadioButton]::new(); $rb.Style = $win.Resources['SkinItem']; $rb.GroupName = 'base'; $rb.Tag = $o.Tag
        $sp = [Windows.Controls.StackPanel]::new(); $sp.Orientation = 'Horizontal'
        $ic = [Windows.Controls.TextBlock]::new(); $ic.Style = $win.Resources['Icon']; $ic.Text = [string][char]$o.I; $ic.Foreground = B '#FF66AB'; $ic.Margin = [Windows.Thickness]::new(0, 0, 10, 0)
        $tx = [Windows.Controls.StackPanel]::new()
        $t1 = [Windows.Controls.TextBlock]::new(); $t1.Text = $o.T; $t1.FontWeight = 'SemiBold'
        $t2 = New-Text $o.S 11 '#8F86A0'
        [void]$tx.Children.Add($t1); [void]$tx.Children.Add($t2); [void]$sp.Children.Add($ic); [void]$sp.Children.Add($tx)
        $rb.Content = $sp
        [void]$StartList.Children.Add($rb)
        if ($o.Tag) { $starter = $rb } else { $blank = $rb }
    }
    foreach ($d in $script:skinDirs) {
        $rb = [Windows.Controls.RadioButton]::new(); $rb.Style = $win.Resources['SkinItem']; $rb.GroupName = 'base'
        $t = [Windows.Controls.TextBlock]::new(); $t.Text = $d.Name; $t.TextTrimming = 'CharacterEllipsis'   # colour inherits from the item
        $bin = [Windows.Controls.Button]::new(); $bin.Style = $win.Resources['SkinBin']; $bin.Content = [string][char]0xE74D; $bin.Tag = $rb
        $bin.ToolTip = 'Delete this skin (moves it to the Recycle Bin)'; [Windows.Automation.AutomationProperties]::SetName($bin, "Delete $($d.Name)")
        $bin.Margin = [Windows.Thickness]::new(6, -2, -8, -2); $t.VerticalAlignment = 'Center'
        $bin.Add_Click({ param($s) Remove-Skin $s.Tag })
        $dp = [Windows.Controls.DockPanel]::new(); [Windows.Controls.DockPanel]::SetDock($bin, 'Right')
        [void]$dp.Children.Add($bin); [void]$dp.Children.Add($t)
        $rb.Content = $dp; $rb.ToolTip = $d.Name; $rb.Tag = $d.FullName
        [void]$SkinList.Children.Add($rb)
    }
    $SkinCount.Text = "YOUR SKINS ($($script:skinDirs.Count))"
    foreach ($rb in @($StartList.Children) + @($SkinList.Children)) {
        $rb.Add_Checked({ param($s) if ($s.Tag -eq 'starter') { Use-StarterTemplate } else { Set-Base $(if ($s.Tag) { $s.Tag } else { $null }) } })
    }
    $SkinSearch.Add_TextChanged({
            $q = $SkinSearch.Text.Trim()
            foreach ($rb in $SkinList.Children) { $rb.Visibility = if (-not $q -or $rb.ToolTip -like "*$q*") { 'Visible' } else { 'Collapsed' } }
        })

    foreach ($s in $CurFill, $CurBorder, $HcRing, $HcApproach, $NumFill, $NumOutline, $TintColor) {
        Set-Swatch $s $s.Tag
        $s.Add_MouseLeftButtonUp({ param($x) [void](Select-Color $x) })
    }
    $CurGo.Add_Click({ Invoke-CursorGen })
    $HcGo.Add_Click({ Invoke-CircleGen })
    $HcInstafade.Add_Click({ Switch-Instafade })
    $HcOwnAp.Add_Click({
            if ($HcOwnAp.IsChecked -and $HcApproach.Tag -eq '#FFFFFF') { [void](Select-Color $HcApproach) }   # still the default: ask for a colour
            Switch-OwnApproach
        })
    $HcApproach.Add_MouseLeftButtonUp({ if ($HcOwnAp.IsChecked) { Switch-OwnApproach } })   # runs after the colour picker above
    $NumGo.Add_Click({ Invoke-NumberGen })
    $TintGo.Add_Click({ Invoke-Tint })

    Add-Type -AssemblyName System.Net.Http
    $aiTimer = [Windows.Threading.DispatcherTimer]::new(); $aiTimer.Interval = [TimeSpan]::FromMilliseconds(250); $aiTimer.Add_Tick({ Watch-Ai })
    $script:ai = Read-AiSettings; $script:aiProv = $script:ai.Provider
    $AiUrl.Text = $script:ai.Url
    if ($script:ai.Key) { $AiKey.Password = [Net.NetworkCredential]::new('', $script:ai.Key).Password }
    if ($script:aiProv -eq 'claude') { $AiClaude.IsChecked = $true }
    Set-AiProvider
    $AiLocal.Add_Checked({ Set-AiProvider }); $AiClaude.Add_Checked({ Set-AiProvider })
    $AiRefresh.Add_Click({ Get-AiModels })
    $AiGo.Add_Click({ Invoke-AiTheme })
    $ImportBtn.Add_Click({ Import-ForSelected })
    $ResetBtn.Add_Click({ Reset-Selected })
    $HideHp.Add_Click({ Hide-HpBar })
    $BrowserBtn.Add_Click({ Start-Process 'https://github.com/FirdausYudha/Osu-Beatmap-Browser' })
    $ModuleBtn.Add_Click({ Start-Process 'https://github.com/FirdausYudha/Osu-Skin-Studio/blob/main/docs/MODULE.md' })
    $script:soundCopies = @{}
    # play mode: runs only while the mouse is over the preview; stops when it leaves or you switch to another window (osu!)
    $script:gFrame = [EventHandler] { try { Step-Game } catch { $msg = $_.Exception.Message; Stop-Game; $Status.Text = "Play mode stopped: $msg" } }
    $PvBox.Add_MouseEnter({ if ($win.IsActive -and -not $script:pvDrag) { Start-Game } })
    $PvBox.Add_MouseLeave({ Stop-Game })
    $SideBtn.Add_Click({ Switch-Sidebar })
    $CandSearch.Add_TextChanged({ if ($script:selKey) { Show-Candidates } })
    $ElemSearch.Add_TextChanged({
            $script:view = if ($ElemSearch.Text.Trim()) { 'search' } elseif ($script:missRb.IsChecked) { 'missing' } else { 'cat' }
            Show-List; Update-Preview
        })
    $PaceSlider.Add_ValueChanged({ $v = $PaceSlider.Value; $PaceText.Text = 'AR ' + $v.ToString('0.#', [Globalization.CultureInfo]::InvariantCulture) + $(if ($v -lt 4) { ' slow' } elseif ($v -gt 7) { ' fast' } else { '' }) })
    $PvBox.Add_MouseLeftButtonDown({ param($s, $e) if ($script:g) { Press-Game 'L'; $e.Handled = $true } else { Invoke-PreviewHit } })
    $PvBox.Add_MouseLeftButtonUp({ Release-Game 'L' })
    $StopSnd.Add_Click({ Stop-Sound })
    $script:pvZoom = 1.0; $script:pvOx = 0.0; $script:pvOy = 0.0; $script:pvDrag = $null
    $ZoomIn.Add_Click({ Invoke-PvZoom 1.25 })
    $ZoomOut.Add_Click({ Invoke-PvZoom 0.8 })
    $ZoomReset.Add_Click({ $script:pvZoom = 1.0; $script:pvOx = 0.0; $script:pvOy = 0.0; Set-PvView })
    $PvBox.Add_MouseWheel({ param($s, $e) $p = $e.GetPosition($PvBox); Invoke-PvZoom $(if ($e.Delta -gt 0) { 1.2 } else { 1 / 1.2 }) $p.X $p.Y; $e.Handled = $true })
    $PvBox.Add_MouseRightButtonDown({ param($s, $e) if ($script:g) { Press-Game 'R'; $e.Handled = $true; return }; $script:pvDrag =@{ P = $e.GetPosition($PvBox); X = $script:pvOx; Y = $script:pvOy }; [void]$PvBox.CaptureMouse(); $PvBox.Cursor = 'SizeAll' })
    $PvBox.Add_MouseMove({ param($s, $e)
            if (-not $script:pvDrag) { return }
            $p = $e.GetPosition($PvBox); $script:pvOx = $script:pvDrag.X + $p.X - $script:pvDrag.P.X; $script:pvOy = $script:pvDrag.Y + $p.Y - $script:pvDrag.P.Y; Set-PvView })
    $PvBox.Add_MouseRightButtonUp({ if ($script:g) { Release-Game 'R'; return }; $script:pvDrag = $null; $PvBox.ReleaseMouseCapture(); $PvBox.Cursor = 'Hand' })
    $PvBox.Add_SizeChanged({ Set-PvView })
    $PvGrip.Add_DragDelta({ param($s, $e) $PvBox.Height = [math]::Min(560.0, [math]::Max(150.0, $PvBox.Height + $e.VerticalChange)) })
    $SaveNew.Add_Click({ Save-NewSkin })
    $Overwrite.Add_Click({ Save-OverBase })
    $ExportOsk.Add_Click({ Export-Osk })
    $win.Add_Activated({ Start-PreviewAnim })
    $win.Add_Deactivated({ Stop-Game; Stop-PreviewAnim })   # nothing runs while you're in osu!, so it costs nothing in the background
    $AiModels.Add_SelectionChanged({ if ($AiModels.SelectedItem) { $AiModel.Text = $AiModels.SelectedItem; $AiModels.Visibility = 'Collapsed' } })
    $win.Add_KeyDown({
            param($s, $e)
            if ($e.Key -eq 'S' -and [Windows.Input.Keyboard]::Modifiers -eq 'Control') { $e.Handled = $true; Save-NewSkin; return }
            if ($e.Key -eq 'Escape') { Stop-Sound; return }
            if ($e.Key -eq 'F' -and [Windows.Input.Keyboard]::Modifiers -eq 'Control') { $e.Handled = $true; [void]$ElemSearch.Focus(); $ElemSearch.SelectAll(); return }
            if ($e.Key -eq 'B' -and [Windows.Input.Keyboard]::Modifiers -eq 'Control') { $e.Handled = $true; Switch-Sidebar; return }
            # Z / X tap like in game, unless you're typing somewhere
            $typing = [Windows.Input.Keyboard]::FocusedElement -is [Windows.Controls.TextBox] -or [Windows.Input.Keyboard]::FocusedElement -is [Windows.Controls.PasswordBox]
            if (($e.Key -eq 'Z' -or $e.Key -eq 'X') -and -not $e.IsRepeat -and -not $typing) {
                $e.Handled = $true
                if ($script:g) { Press-Game "$($e.Key)" } else { Invoke-PreviewHit }
            }
        })
    $win.Add_KeyUp({ param($s, $e) if ($e.Key -eq 'Z' -or $e.Key -eq 'X') { Release-Game "$($e.Key)" } })
    $win.Add_SourceInitialized({ try { [Px]::DarkTitle([Windows.Interop.WindowInteropHelper]::new($win).Handle, 0x001C1417) } catch {} })
    $win.Add_Closed({ Stop-Game; if ($script:gAssets) { foreach ($pool in $script:gAssets.Fx.Values) { foreach ($p in $pool) { $p.Dispose() } } }; $player.Dispose(); Remove-Item -LiteralPath $script:work -Recurse -Force -ErrorAction SilentlyContinue })

    Show-IniForm
    $blank.IsChecked = $true   # triggers Set-Base with the template
    [void]$win.ShowDialog()
} catch {
    [Windows.MessageBox]::Show("$_`n`n$($_.ScriptStackTrace)", 'osu! skin studio') | Out-Null
}
