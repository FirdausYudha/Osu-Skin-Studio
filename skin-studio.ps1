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
    // premultiplied pixels without alpha are added to what is behind them (osu!'s additive blending)
    public static void NoAlpha(byte[] p) { for (int i = 3; i < p.Length; i += 4) p[i] = 0; }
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
    # standard names, shared by every key count; a skin's [Mania] sections can point each one at another file
    'Mania'       = @(foreach ($c in '1', '2', 'S') { "mania-note$c"; "mania-note${c}H"; "mania-note${c}L"; "mania-note${c}T" }) +
                    @(foreach ($c in '1', '2', 'S') { "mania-key$c"; "mania-key${c}D" }) +
                    'mania-stage-left', 'mania-stage-right', 'mania-stage-bottom', 'mania-stage-hint', 'mania-stage-light', 'lightingN', 'lightingL', 'mania-warningarrow',
                    'mania-hit300g', 'mania-hit300', 'mania-hit200', 'mania-hit100', 'mania-hit50', 'mania-hit0', 'comboburst-mania'
}
$CATALOG['Menu sounds'] = @($CATALOG['Menu sounds'] | ForEach-Object { $_ })   # flatten the nested menu-* list
$SOUND_GROUPS = 'Hitsounds', 'Taiko & nightcore', 'Game sounds', 'Menu sounds'
$soundKeys = [Collections.Generic.HashSet[string]]::new()
foreach ($c in $SOUND_GROUPS) { foreach ($k in $CATALOG[$c]) { [void]$soundKeys.Add($k) } }

# osu!mania has no sounds of its own: it plays these. sliderslide only sounds on maps converted from osu!
$MANIA_SOUNDS = @(foreach ($set in 'normal', 'soft', 'drum') { foreach ($s in 'hitnormal', 'hitwhistle', 'hitfinish', 'hitclap', 'sliderslide') { "$set-$s" } }) + 'combobreak', 'comboburst'
$MANIA_KEYS = (1..10) + @(12, 14, 16, 18)
$maniaKeys = [Collections.Generic.HashSet[string]]::new([string[]]$CATALOG['Mania'])
$MANIA_INI = @{   # skin.ini lines that replace an image for the whole stage (notes and keys have one per column)
    'mania-stage-left' = 'StageLeft'; 'mania-stage-right' = 'StageRight'; 'mania-stage-bottom' = 'StageBottom'; 'mania-stage-hint' = 'StageHint'; 'mania-stage-light' = 'StageLight'
    'lightingN' = 'LightingN'; 'lightingL' = 'LightingL'; 'mania-warningarrow' = 'WarningArrow'
    'mania-hit0' = 'Hit0'; 'mania-hit50' = 'Hit50'; 'mania-hit100' = 'Hit100'; 'mania-hit200' = 'Hit200'; 'mania-hit300' = 'Hit300'; 'mania-hit300g' = 'Hit300g'
}
# L = label, D = osu!'s default, Add = per-column list with (keys + Add) numbers, H = explanation
$MANIA_FIELDS = @(
    @{ K = 'ColumnWidth'; L = 'Column width'; D = '30'; Add = 0; H = 'One number for every column, or one per column: 40,30,30,40. The field is 480 high.' }
    @{ K = 'ColumnStart'; L = 'Stage position (X)'; D = '136'; H = 'ColumnStart: where the first column begins, from the left. The preview always centres the stage.' }
    @{ K = 'HitPosition'; L = 'Hit position (Y)'; D = '402'; H = 'HitPosition: height of the judgement line, from the top. Higher number = lower on screen (480 = bottom).' }
    @{ K = 'LightPosition'; L = 'Light position (Y)'; D = '413'; H = 'LightPosition: bottom of the light above a pressed key.' }
    @{ K = 'ScorePosition'; L = 'Judgement (Y)'; D = '300'; H = 'ScorePosition: where 300 / 200 / miss show up.' }
    @{ K = 'ComboPosition'; L = 'Combo (Y)'; D = '111'; H = 'ComboPosition: height of the combo number.' }
    @{ K = 'WidthForNoteHeightScale'; L = 'Note height'; D = 'same as width'; H = 'WidthForNoteHeightScale: notes get the height they would have in a column this wide.' }
    @{ K = 'ColumnSpacing'; L = 'Gap between columns'; D = '0'; Add = -1; H = 'ColumnSpacing: one number for every gap, or a list.' }
    @{ K = 'ColumnLineWidth'; L = 'Column lines'; D = '2'; Add = 1; H = 'ColumnLineWidth: thickness of the lines between columns, 0 = none.' }
    @{ K = 'BarlineHeight'; L = 'Bar line height'; D = '1.2'; H = 'BarlineHeight: the line for every bar of the song, 0 = none. Not in the preview.' }
    @{ K = 'JudgementLine'; L = 'Extra judgement line'; D = '1'; H = 'JudgementLine: 1 = thin line over the stage hint, 0 = off.' }
    @{ K = 'KeysUnderNotes'; L = 'Keys under notes'; D = '0'; H = 'KeysUnderNotes: 1 = notes pass over the keys, 0 = behind them.' }
    @{ K = 'NoteBodyStyle'; L = 'Hold body style'; D = 'repeat'; H = 'NoteBodyStyle: 0 = stretch the body image over the whole hold note, other values repeat it. Needs skin Version 2.5. The preview always stretches.' }
    @{ K = 'UpsideDown'; L = 'Upside down'; D = '0'; H = 'UpsideDown: 1 = notes always go up. Not in the preview.' }
    @{ K = 'SpecialStyle'; L = 'Special lane'; D = '0'; H = 'SpecialStyle, for even key counts above 4: 1 = the left lane is special (S), 2 = the right lane.' }
    @{ K = 'Colour#'; L = 'Column background'; D = '0,0,0,255'; Color = $true; H = 'Colour1 ... for every column. The fourth number is how solid it is: 0 = see-through, 255 = solid.' }
    @{ K = 'ColourLight#'; L = 'Key light'; D = '55,255,255'; Color = $true; H = 'ColourLight1 ... for every column: colour of the light above a pressed key.' }
    @{ K = 'ColourColumnLine'; L = 'Column line colour'; D = '255,255,255,255'; Color = $true; H = 'ColourColumnLine' }
    @{ K = 'ColourJudgementLine'; L = 'Judgement line colour'; D = '255,255,255'; Color = $true; H = 'ColourJudgementLine' }
    @{ K = 'ColourHold'; L = 'Combo while holding'; D = '255,191,51,255'; Color = $true; H = 'ColourHold: combo number colour during a hold note. Not in the preview.' }
)

$INI_FIELDS = @(
    @{ K = 'Name'; S = 'General' }, @{ K = 'Author'; S = 'General' },
    @{ K = 'Version'; S = 'General'; Hint = '2.0 or higher: circle numbers vanish on hit. 2.5 or higher: every osu!mania setting' },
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
$script:maniaK = 4; $script:maniaFrom = $null; $script:maniaInis = @{}; $script:maniaOpen = $false; $script:mAssets = $null; $script:mPics = @{}
$script:work = Join-Path $env:TEMP "osu-skin-studio\$PID"
$settingsFile = Join-Path $PSScriptRoot 'settings.txt'

# ---------- logic (no UI) ----------

function Test-Sound($key) { $soundKeys.Contains($key) }

function Get-ElementNames($key) {
    if (Test-Sound $key) { "$key.wav", "$key.ogg", "$key.mp3" } else { "$key@2x.png", "$key.png" }
}

# files for an element inside one skin folder: the first sound found, or the @2x and SD images
function Find-Element($dir, $key, [int]$col = -1) {
    if (-not $dir) { return @() }
    $name = $key
    if ($maniaKeys.Contains("$key")) { $p = Get-ManiaPath $dir $key $col; $dir = [IO.Path]::GetDirectoryName($p); $name = [IO.Path]::GetFileName($p) }
    $found = @(foreach ($n in Get-ElementNames $name) { $p = Join-Path $dir $n; if ([IO.File]::Exists($p)) { $p } })
    if (Test-Sound $key) { return @($found | Select-Object -First 1) }
    # animation (key-0.png, key-1.png, ...): osu! plays it instead of the plain image, so the frames come first
    if ([IO.File]::Exists((Join-Path $dir "$name-0.png")) -or [IO.File]::Exists((Join-Path $dir "$name-0@2x.png"))) {
        $re = "^$([regex]::Escape($name))-(\d+)(@2x)?\.png$"
        $frames = foreach ($f in [IO.Directory]::GetFiles($dir, "$name-*.png")) { if ([IO.Path]::GetFileName($f) -match $re) { [pscustomobject]@{ F = $f; N = [int]$Matches[1]; Sd = -not $Matches[2] } } }
        $found = @($frames | Sort-Object N, Sd | ForEach-Object F) + $found
    }
    $found
}

function Get-Frames($files, $key) { $re = "^$(if ($maniaKeys.Contains("$key")) { '.+' } else { [regex]::Escape($key) })-\d+(@2x)?\.png$"; foreach ($f in $files) { if ([IO.Path]::GetFileName($f) -match $re) { $f } } }

# the file that shows an element best: the one with the most in it (animations often start with blank or faint frames)
function Get-Thumb($files) {
    $files = @($files); if ($files.Count -lt 2) { return $files[0] }
    $best = $files[0]; $max = -1
    foreach ($f in $files) { $n = [Px]::Ink([IO.File]::ReadAllBytes($f)); if ($n -gt $max) { $max = $n; $best = $f } }
    $best
}

function Get-Current($key, [int]$col = -1) {
    if ($script:over.ContainsKey($key)) { return @($script:over[$key].Files) }
    @(Find-Element $(if ($script:maniaFrom -and $maniaKeys.Contains("$key")) { $script:maniaFrom.Dir } else { $script:baseDir }) $key $col)
}

# the installed skin an element comes from when you haven't changed it: the base, or the skin you took the mania look from
function Get-SourceDir($key) { if ($script:maniaFrom -and $maniaKeys.Contains("$key")) { $script:maniaFrom.Src } else { $script:baseDir } }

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
    if ($script:maniaFrom) {   # another skin's mania look: the base's own standard mania files would mix with it
        foreach ($f in [IO.Directory]::GetFiles($target, '*.png')) {
            if ([IO.Path]::GetFileName($f) -match '^(.+?)(-\d+)?(@2x)?\.png$' -and $maniaKeys.Contains($Matches[1])) { [IO.File]::Delete($f) }
        }
        Copy-Tree $script:maniaFrom.Dir $target   # its skin.ini is replaced below
    }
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
    [IO.File]::WriteAllLines((Join-Path $target 'skin.ini'), [string[]]@(Get-BuildIni), [Text.UTF8Encoding]::new($false))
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

# ---------- osu!mania (logic) ----------
# skin.ini has one [Mania] section per key count. Each can set sizes and point columns at other image files;
# without those lines osu! uses the standard names (mania-note1 ...), spread over the columns like this:
$MANIA_LAYOUT = @{ 1 = 'S'; 2 = '11'; 3 = '1S1'; 4 = '1221'; 5 = '12S21'; 6 = '121121'; 7 = '121S121'; 8 = '12122121'; 9 = '1212S2121' }

# the column types (1, 2, S) of a key count; SpecialStyle 1 / 2 puts an S lane at the left / right of even key counts above 4
function Get-ManiaLayout([int]$k, $special = '') {
    if ($k -ge 10) { return (Get-ManiaLayout ($k / 2) $special) + (Get-ManiaLayout ($k / 2) $(if ("$special" -eq '1') { '2' } elseif ("$special" -eq '2') { '1' })) }   # two stages
    if ($k -gt 4 -and $k % 2 -eq 0) { if ("$special" -eq '1') { return 'S' + $MANIA_LAYOUT[$k - 1] } elseif ("$special" -eq '2') { return $MANIA_LAYOUT[$k - 1] + 'S' } }
    "$($MANIA_LAYOUT[$k])"
}

# the skin.ini line that can replace an element's file (per column for notes and keys); nothing for comboburst-mania
function Get-ManiaIniKey($key, $col) {
    if ($key -match '^mania-(key|note)[12S](\w?)$') { return $(if ($Matches[1] -eq 'key') { 'KeyImage' } else { 'NoteImage' }) + $col + $Matches[2].ToUpper() }
    $MANIA_INI["$key"]
}

# every [Mania] section as key count -> settings
function Read-ManiaIni($lines) {
    $all = @{}; $cur = $null
    foreach ($l in $lines) {
        if ($l -match '^\s*\[(.+?)\]') { $cur = $null; if ($Matches[1].Trim() -eq 'Mania') { $cur = @{} } }
        elseif ($null -ne $cur -and $l -match '^\s*(\w+)\s*:(.*)$') {
            $n = $Matches[1]; $v = ($Matches[2] -replace '//.*').Trim()
            if ($n -eq 'Keys') { $k = 0; if ([int]::TryParse($v, [ref]$k) -and -not $all.ContainsKey($k)) { $all[$k] = $cur } }
            elseif (-not $cur.ContainsKey($n)) { $cur[$n] = $v }
        }
    }
    $all
}

# the [Mania] sections of a skin folder, read once
function Get-DirMania($dir) {
    if (-not $script:maniaInis.ContainsKey($dir)) {
        $p = Join-Path $dir 'skin.ini'
        $script:maniaInis[$dir] = Read-ManiaIni $(if ([IO.File]::Exists($p)) { [IO.File]::ReadAllLines($p) })
    }
    $script:maniaInis[$dir]
}

# where a skin keeps a mania element for the chosen key count (full path, no extension); -1 = the first column that uses it
function Get-ManiaPath($dir, $key, [int]$col = -1) {
    $root = Join-Path $dir $key
    $sec = (Get-DirMania $dir)[[int]$script:maniaK]
    if (-not $sec) { return $root }
    if ($col -lt 0 -and $key -match '^mania-(key|note)([12S])') { $col = (Get-ManiaLayout $script:maniaK $sec['SpecialStyle']).IndexOf($Matches[2].ToUpper()); if ($col -lt 0) { return $root } }
    $ik = Get-ManiaIniKey $key $col
    $p = if ($ik) { $sec[$ik] }
    if (-not $p) { return $root }
    try { $full = [IO.Path]::GetFullPath((Join-Path $dir ($p -replace '\.png$'))) } catch { return $root }
    if ($full.StartsWith("$dir\", [StringComparison]::OrdinalIgnoreCase)) { $full } else { $root }   # never read outside the skin folder
}

# images taken from a [Mania] path have their own names (Bar\note1.png): give them the element's standard name
function ConvertTo-ManiaNames($key, $files) {
    $re = "^$([regex]::Escape($key))(-\d+)?(@2x)?\.png$"
    $leaves = @($files | ForEach-Object { [IO.Path]::GetFileName($_) })
    if (-not @($leaves | Where-Object { $_ -notmatch $re }).Count) { return $files }
    $anim = [bool]@($leaves | Where-Object { $_ -match '-0(@2x)?\.png$' }).Count
    $dir = New-WorkDir
    foreach ($f in $files) {
        $end = if ($anim -and $f -match '(-\d+(@2x)?\.png)$') { $Matches[1] } elseif ($f -like '*@2x.png') { '@2x.png' } else { '.png' }
        $p = Join-Path $dir "$key$end"; [IO.File]::Copy($f, $p, $true); $p
    }
}

# first and last + 1 line of a key count's [Mania] section in the skin.ini being edited
function Find-ManiaSection([int]$k) {
    $lines = $script:ini
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -notmatch '^\s*\[\s*Mania\s*\]') { continue }
        $hit = $false
        for ($e = $i + 1; $e -lt $lines.Count -and $lines[$e] -notmatch '^\s*\['; $e++) { if ($lines[$e] -match "^\s*Keys\s*:\s*$k\b") { $hit = $true } }
        if ($hit) { return ($i + 1), $e }
        $i = $e - 1
    }
}

# set or remove (empty value) one setting of one key count, creating its section if needed
function Set-ManiaIni([int]$k, $key, $value) {
    $lines = $script:ini; $s = Find-ManiaSection $k
    if (-not $s) { if ($value -ne '') { foreach ($l in '', '[Mania]', "Keys: $k", "${key}: $value") { $lines.Add($l) } }; return }
    $end = $s[1]
    for ($i = $s[0]; $i -lt $end; $i++) {
        if ($lines[$i] -match "^\s*$([regex]::Escape($key))\s*:") { if ($value -eq '') { $lines.RemoveAt($i) } else { $lines[$i] = "${key}: $value" }; return }
    }
    if ($value -eq '') { return }
    while ($end -gt $s[0] -and $lines[$end - 1].Trim() -eq '') { $end-- }
    $lines.Insert($end, "${key}: $value")
}

function Get-ManiaLines($lines) { $on = $false; foreach ($l in $lines) { if ($l -match '^\s*\[') { $on = $l -match '^\s*\[\s*Mania\s*\]' }; if ($on) { $l } } }

# swaps all [Mania] sections of the skin.ini being edited for another skin's
function Set-ManiaLines($new) {
    $on = $false
    $keep = @(foreach ($l in $script:ini) { if ($l -match '^\s*\[') { $on = $l -match '^\s*\[\s*Mania\s*\]' }; if (-not $on) { $l } })
    $script:ini = [Collections.Generic.List[string]]::new([string[]]($keep + @('') + @($new)))
}

# copies a skin's whole mania look to a folder: standard files, files its [Mania] sections point at, and those sections
function Copy-ManiaSet($from, $to) {
    $was = $script:maniaK; $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    try {
        foreach ($k in @(0) + @((Get-DirMania $from).Keys)) {   # 0 has no section: the standard names
            $script:maniaK = $k
            $lay = if ($k) { Get-ManiaLayout $k (Get-DirMania $from)[$k]['SpecialStyle'] } else { '' }
            foreach ($key in $CATALOG['Mania']) {
                $t = if ($key -match '^mania-(key|note)([12S])') { $Matches[2] }
                $cols = if ($k -and $t) { 0..($lay.Length - 1) | Where-Object { [string]$lay[$_] -eq $t } } else { -1 }
                foreach ($c in $cols) {
                    foreach ($f in @(Find-Element $from $key $c)) {
                        if (-not $f -or -not $seen.Add($f)) { continue }
                        $p = $to + $f.Substring($from.Length); [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($p)); [IO.File]::Copy($f, $p, $true)
                    }
                }
            }
        }
    } finally { $script:maniaK = $was }
    $ini = Join-Path $from 'skin.ini'
    [IO.File]::WriteAllLines((Join-Path $to 'skin.ini'), [string[]]@(if ([IO.File]::Exists($ini)) { Get-ManiaLines ([IO.File]::ReadAllLines($ini)) }))
}

# skin.ini as it is saved. An element you changed is saved under its standard name, so [Mania] lines that point it elsewhere are left out
function Get-BuildIni {
    $mine = @($script:over.Keys | Where-Object { $maniaKeys.Contains("$_") })
    if (-not $mine.Count) { return $script:ini.ToArray() }
    $all = Read-ManiaIni $script:ini; $drop = @{}
    foreach ($k in $all.Keys) {
        $drop[$k] = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
        $lay = Get-ManiaLayout $k $all[$k]['SpecialStyle']
        foreach ($m in $mine) {
            if ($m -match '^mania-(key|note)([12S])') { $t = $Matches[2]; for ($i = 0; $i -lt $lay.Length; $i++) { if ([string]$lay[$i] -eq $t) { [void]$drop[$k].Add((Get-ManiaIniKey $m $i)) } } }
            else { [void]$drop[$k].Add("$(Get-ManiaIniKey $m 0)") }
        }
    }
    $out = [Collections.Generic.List[string]]::new(); $lines = $script:ini; $set = $null
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -match '^\s*\[') {
            $set = $null
            if ($lines[$i] -match '^\s*\[\s*Mania\s*\]') {
                for ($e = $i + 1; $e -lt $lines.Count -and $lines[$e] -notmatch '^\s*\['; $e++) { if ($lines[$e] -match '^\s*Keys\s*:\s*(\d+)') { $set = $drop[[int]$Matches[1]]; break } }
            }
        } elseif ($set -and $lines[$i] -match '^\s*(\w+)\s*:' -and $set.Contains($Matches[1])) { continue }
        $out.Add($lines[$i])
    }
    $out.ToArray()
}

# numbers from a mania setting, filled up to $n values with the default
function Get-ManiaNums($ini, $name, [int]$n, [double]$default) {
    $p = @("$($ini[$name])" -split '\s*,\s*'); $v = 0.0
    @(for ($i = 0; $i -lt $n; $i++) { if ($i -lt $p.Count -and [double]::TryParse($p[$i], 'Float', [Globalization.CultureInfo]::InvariantCulture, [ref]$v)) { $v } else { $default } })
}

function Get-ManiaColor($ini, $name, $default) {
    $p = @("$($ini[$name])" -split '\s*,\s*'); if ($p.Count -lt 3) { $p = @($default -split ',') }
    try { [Windows.Media.Color]::FromArgb($(if ($p.Count -gt 3) { [byte]$p[3] } else { 255 }), [byte]$p[0], [byte]$p[1], [byte]$p[2]) } catch { [Windows.Media.Colors]::Black }
}

# what the settings form shows and writes: 'Colour#' stands for Colour1 ... ColourK; one number fills a whole per-column list
function Get-ManiaField($f) {
    $sec = (Read-ManiaIni $script:ini)[[int]$script:maniaK]; if (-not $sec) { return '' }
    if ($f.K -notlike '*#') { return "$($sec[$f.K])" }
    $v = @(1..$script:maniaK | ForEach-Object { "$($sec[$f.K.Replace('#', "$_")])" } | Select-Object -Unique)
    if ($v.Count -eq 1) { $v[0] } else { '' }
}
function Set-ManiaField($f, $text) {
    $k = $script:maniaK
    if ($f.K -like '*#') { foreach ($i in 1..$k) { Set-ManiaIni $k $f.K.Replace('#', "$i") $text }; return }
    if ($f.ContainsKey('Add') -and $text -match '^[\d.]+$') { $n = $k + $f.Add; $text = if ($n -gt 0) { (@($text) * $n) -join ',' } else { '' } }
    Set-ManiaIni $k $f.K $text
}

# "columns 1 and 4 in 4K", so the standard names make sense
function Get-ManiaHint($key) {
    $what = switch -Regex ($key) {
        '^mania-note.H$' { 'Start of a hold note' } '^mania-note.L$' { 'Body of a hold note, stretched to its length' } '^mania-note.T$' { 'End of a hold note. Missing = osu! uses the start image, flipped from skin Version 2.5' }
        '^mania-note' { 'Normal note' } '^mania-key.D$' { 'Key while pressed' } '^mania-key' { 'Key while not pressed' }
        'stage-left' { 'Left edge of the stage, stretched to its full height' } 'stage-right' { 'Right edge of the stage, stretched to its full height' }
        'stage-bottom' { 'Drawn over the bottom of the stage, not stretched' } 'stage-hint' { 'The judgement line, at HitPosition' } 'stage-light' { 'Light above a pressed key, coloured by ColourLight' }
        'lightingN' { 'Flash when you hit a note (colours are added to the background)' } 'lightingL' { 'Light while you hold a hold note (colours are added to the background)' }
        'warningarrow' { 'Arrow shown shortly before the map starts; draw it pointing down' } 'hit300g' { 'The best judgement, MAX (rainbow 300)' }
        'mania-hit' { 'Judgement, shown at ScorePosition' } 'comboburst' { 'Picture that slides in at combo milestones, up to 768 px high' }
    }
    if ($key -notmatch '^mania-(key|note)([12S])') { return "$what." }
    $t = $Matches[2]; $sec = (Read-ManiaIni $script:ini)[[int]$script:maniaK]; $lay = Get-ManiaLayout $script:maniaK $(if ($sec) { $sec['SpecialStyle'] })
    $cols = @(for ($i = 0; $i -lt $lay.Length; $i++) { if ([string]$lay[$i] -eq $t) { $i + 1 } })
    "$what. $(if ($cols.Count) { "$($script:maniaK)K uses it in column $($cols -join ', ')." } else { "$($script:maniaK)K doesn't use it, other key counts do." })"
}

# ---------- updates from GitHub (logic) ----------
# These run in a background runspace, so they only use each other and their parameters.
$UPDATE_API = 'https://api.github.com/repos/FirdausYudha/Osu-Skin-Studio'
$UPDATE_RAW = 'https://raw.githubusercontent.com/FirdausYudha/Osu-Skin-Studio'

function Get-Web($url) {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $c = [Net.WebClient]::new(); $c.Headers.Add('User-Agent', 'osu-skin-studio')
    try { , $c.DownloadData($url) } finally { $c.Dispose() }
}

# git's own fingerprint of a file
function Get-BlobSha([byte[]]$bytes) {
    $sha = [Security.Cryptography.SHA1]::Create()
    try { ([BitConverter]::ToString($sha.ComputeHash([byte[]]([Text.Encoding]::ASCII.GetBytes("blob $($bytes.Length)") + [byte]0 + $bytes))) -replace '-').ToLower() } finally { $sha.Dispose() }
}

# CRLF <-> LF without touching any other byte (GitHub stores LF, Windows scripts use CRLF)
function Set-LineEnds([byte[]]$bytes, $eol) { $l1 = [Text.Encoding]::GetEncoding(28591); , $l1.GetBytes($l1.GetString($bytes).Replace("`r`n", "`n").Replace("`n", $eol)) }

function Test-SameFile($path, $sha) {
    if (-not [IO.File]::Exists($path)) { return $false }
    $b = [IO.File]::ReadAllBytes($path)
    (Get-BlobSha $b) -eq $sha -or (Get-BlobSha (Set-LineEnds $b "`n")) -eq $sha
}

# the newest commit on main and the app files that differ from it (tools/ and dotfiles aren't part of the app)
function Find-Update($dir, $api) {
    $c = [Text.Encoding]::UTF8.GetString((Get-Web "$api/commits/main")) | ConvertFrom-Json
    $tree = [Text.Encoding]::UTF8.GetString((Get-Web "$api/git/trees/$($c.sha)?recursive=1")) | ConvertFrom-Json
    $files = @(foreach ($f in $tree.tree) {
            if ($f.type -ne 'blob' -or $f.path -match '^(tools/|\.)|\.\.|[:\\]') { continue }
            if (-not (Test-SameFile (Join-Path $dir $f.path) $f.sha)) { @{ Path = $f.path; Sha = $f.sha } }
        })
    if (-not @($tree.tree | Where-Object { $_.path -eq 'skin-studio.ps1' }).Count) { throw 'GitHub sent an unexpected file list.' }
    @{ Commit = $c.sha; Date = ([datetime]$c.commit.committer.date).ToLocalTime().ToString('d MMM yyyy', [Globalization.CultureInfo]::InvariantCulture); What = ("$($c.commit.message)" -split "`n")[0].Trim(); Files = $files }
}

# downloads and checks everything first, keeps the old files in backups, then swaps; any failure puts the old files back
function Install-Update($dir, $raw, $update, $sync) {
    $new = [ordered]@{}
    foreach ($f in @($update.Files | Sort-Object { $_.Path -eq 'skin-studio.ps1' })) {   # the app itself last
        $b = Get-Web "$raw/$($update.Commit)/$([uri]::EscapeUriString($f.Path))"
        if ((Get-BlobSha $b) -ne $f.Sha) { throw "$($f.Path) arrived damaged. Nothing was changed." }
        if ($f.Path -match '\.(ps1|bat)$') { $b = Set-LineEnds $b "`r`n" }
        if ($f.Path -like '*.ps1') {
            $err = $null; $tok = $null; [void][Management.Automation.Language.Parser]::ParseInput([Text.Encoding]::UTF8.GetString($b), [ref]$tok, [ref]$err)
            if ($err) { throw "The new $($f.Path) has errors, so it was not installed." }
        }
        $new[$f.Path] = $b
    }
    $bk = Join-Path $dir "backups\before update $(Get-Date -Format 'yyyyMMdd-HHmmss')"; [void][IO.Directory]::CreateDirectory($bk)
    $done = [Collections.Generic.List[string]]::new()
    if ($sync) { $sync.Swapping = $true }
    try {
        foreach ($p in $new.Keys) {
            $to = Join-Path $dir $p; $old = Join-Path $bk $p
            if ([IO.File]::Exists($to)) { [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($old)); [IO.File]::Copy($to, $old, $true) }
            [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($to)); $done.Add($p); [IO.File]::WriteAllBytes($to, $new[$p])
        }
    } catch {
        $why = $_.Exception.GetBaseException().Message
        foreach ($p in $done) { $to = Join-Path $dir $p; $old = Join-Path $bk $p; try { if ([IO.File]::Exists($old)) { [IO.File]::Copy($old, $to, $true) } else { [IO.File]::Delete($to) } } catch {} }
        throw "Could not replace the files, so the old version is back. $why"
    } finally { if ($sync) { $sync.Swapping = $false } }
}

# settings.txt: line 1 = Skins folder (may be empty), then 'auto-update: off' if you turned it off
function Test-AutoUpdate { -not ([IO.File]::Exists($settingsFile) -and @([IO.File]::ReadAllLines($settingsFile)) -contains 'auto-update: off') }
function Save-Settings($folder, [bool]$auto) { [IO.File]::WriteAllLines($settingsFile, [string[]]@(@("$folder") + @(if (-not $auto) { 'auto-update: off' })), [Text.UTF8Encoding]::new($true)) }
function Set-AutoUpdate([bool]$on) {
    $folder = if ([IO.File]::Exists($settingsFile)) { @([IO.File]::ReadAllLines($settingsFile))[0] }
    if ($folder -eq 'auto-update: off') { $folder = '' }
    Save-Settings $folder $on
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

    Assert ((Get-ManiaLayout 4) -eq '1221' -and (Get-ManiaLayout 7) -eq '121S121' -and (Get-ManiaLayout 18).Length -eq 18 -and (Get-ManiaLayout 8 1) -eq 'S121S121' -and (Get-ManiaLayout 16 1) -eq 'S121S121121S121S') 'mania column types'
    foreach ($k in $MANIA_KEYS) { Assert ((Get-ManiaLayout $k).Length -eq $k) "mania layout ${k}K" }
    $was = $script:ini
    $script:ini = [Collections.Generic.List[string]]::new([string[]]@('[General]', 'Name: M', '[Mania]', 'Keys: 4', 'NoteImage0: Bar\a // x', 'NoteImage1: Bar\b', 'NoteImage0H: Bar\a', 'StageHint: Bar\h', '', '[Mania]', 'Keys: 7', 'NoteImage0: Bar\c', '[Fonts]', 'ScorePrefix: score'))
    Assert ((Read-ManiaIni $script:ini)[4]['NoteImage0'] -eq 'Bar\a' -and (Read-ManiaIni $script:ini)[7]['NoteImage0'] -eq 'Bar\c') 'mania sections per key count'
    Set-ManiaIni 4 'HitPosition' '450'; Set-ManiaIni 5 'HitPosition' '460'; Set-ManiaIni 9 'HitPosition' ''
    $x = Read-ManiaIni $script:ini; Assert ($x[4]['HitPosition'] -eq '450' -and $x[5]['HitPosition'] -eq '460' -and -not $x[7].ContainsKey('HitPosition') -and -not $x.ContainsKey(9)) 'mania setting goes to its key count'
    $script:maniaK = 4; $f = @{ K = 'ColumnWidth'; Add = 0 }; Set-ManiaField $f '45'; Assert ((Get-ManiaField $f) -eq '45,45,45,45') 'one number fills all columns'
    $f = @{ K = 'Colour#' }; Set-ManiaField $f '1,2,3'; Assert ((Get-ManiaField $f) -eq '1,2,3' -and (Read-ManiaIni $script:ini)[4]['Colour4'] -eq '1,2,3') 'colour for all columns'
    $script:over['mania-note1'] = @{ Files = @(); Label = 'test' }; $x = Read-ManiaIni (Get-BuildIni)
    Assert (-not $x[4].ContainsKey('NoteImage0') -and -not $x[7].ContainsKey('NoteImage0') -and $x[4]['NoteImage1'] -eq 'Bar\b' -and $x[4]['NoteImage0H'] -eq 'Bar\a') 'changed element drops only its own [Mania] lines'
    $script:over.Clear(); $script:ini = $was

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
    # a skin whose [Mania] section points into a subfolder
    $script:over.Clear(); $m = Join-Path $t 'mania skin'; [void][IO.Directory]::CreateDirectory("$m\Bar")
    foreach ($n in 'Bar\a-0.png', 'Bar\a-1.png', 'Bar\b.png', 'Bar\b@2x.png', 'mania-hit300.png', 'cursor.png') { $n | Set-Content -LiteralPath (Join-Path $m $n) }
    'old' | Set-Content -LiteralPath (Join-Path $base 'mania-hit50.png'); 'secret' | Set-Content -LiteralPath (Join-Path $t 'out.png')
    '[General]', 'Version: 2.5', '[Mania]', 'Keys: 4', 'NoteImage0: Bar\a', 'NoteImage1: Bar\b', 'HitPosition: 444', 'StageHint: ..\out' | Set-Content -LiteralPath (Join-Path $m 'skin.ini')
    Assert ((@(Find-Element $m 'mania-note1') | ForEach-Object { [IO.Path]::GetFileName($_) }) -join ',' -eq 'a-0.png,a-1.png') 'mania element through skin.ini'
    Assert (-not @(Find-Element $m 'mania-stage-hint').Count) 'mania path outside the skin ignored'
    Assert ((@(ConvertTo-ManiaNames 'mania-note1' @(Find-Element $m 'mania-note1')) | ForEach-Object { [IO.Path]::GetFileName($_) }) -join ',' -eq 'mania-note1-0.png,mania-note1-1.png') 'mania files get standard names'
    Assert ((@(ConvertTo-ManiaNames 'mania-note2' @(Find-Element $m 'mania-note2')) | ForEach-Object { [IO.Path]::GetFileName($_) }) -join ',' -eq 'mania-note2@2x.png,mania-note2.png') 'mania @2x names'
    $d = New-WorkDir; Copy-ManiaSet $m $d; $script:maniaFrom = @{ Dir = $d; Src = $m; Name = 'm' }; Set-ManiaLines (Get-ManiaLines ([IO.File]::ReadAllLines("$d\skin.ini")))
    $script:over['mania-note2'] = @{ Files = @(ConvertTo-ManiaNames 'mania-note2' @(Find-Element $m 'mania-note2')); Label = 'test' }
    $out2 = Join-Path $t 'out2'; Build-Skin $out2; $x = (Read-ManiaIni ([IO.File]::ReadAllLines("$out2\skin.ini")))[4]
    Assert ([IO.File]::Exists("$out2\Bar\a-1.png") -and [IO.File]::Exists("$out2\mania-hit300.png") -and [IO.File]::Exists("$out2\mania-note2.png") -and -not [IO.File]::Exists("$out2\mania-hit50.png")) 'whole mania look copied, base mania files gone'
    Assert ($x['NoteImage0'] -eq 'Bar\a' -and $x['HitPosition'] -eq '444' -and -not $x.ContainsKey('NoteImage1') -and (Get-Ini 'Author') -eq 'me') 'mania settings copied, the rest of skin.ini kept'
    $px = [byte[]](200, 100, 50, 128); [Px]::Mul($px, 255, 255, 255); Assert (($px -join ',') -eq '200,100,50,128') 'white combo colour changes nothing'
    [Px]::Mul($px, 0, 255, 51); Assert (($px -join ',') -eq '40,100,0,128') 'combo colour multiplies'
    $g = New-Glyph '7' 'Segoe UI Black' 64 ([Windows.Media.Colors]::White) ([Windows.Media.Colors]::Black)
    Assert ($g.PixelWidth -gt 20 -and $g.PixelHeight -gt 40) 'number glyph renders'
    Assert ((Get-BlobSha ([byte[]]@())) -eq 'e69de29bb2d1d6434b8b29ae775ad8c2e48c5391') 'git fingerprint'
    $u = Join-Path $t 'app'; [void][IO.Directory]::CreateDirectory("$u\docs"); $lf = [Text.Encoding]::UTF8.GetBytes("'new'`n'b'`n"); $doc = [Text.Encoding]::UTF8.GetBytes("# new`n"); $same = [Text.Encoding]::UTF8.GetBytes("a`nb`n")
    [IO.File]::WriteAllText("$u\skin-studio.ps1", "'old'`r`n"); [IO.File]::WriteAllText("$u\docs\A.md", '# old'); [IO.File]::WriteAllText("$u\same.bat", "a`r`nb`r`n")
    $entries = foreach ($x in @('skin-studio.ps1', $lf), @('docs/A.md', $doc), @('docs/B.md', $doc), @('same.bat', $same), @('tools/x.ps1', $doc), @('.gitignore', $doc), @('../evil.ps1', $doc)) { "{`"path`":`"$($x[0])`",`"type`":`"blob`",`"sha`":`"$(Get-BlobSha $x[1])`"}" }
    $script:web = @{ 'api/commits/main' = [Text.Encoding]::UTF8.GetBytes('{"sha":"abc","commit":{"message":"Title\nmore","committer":{"date":"2026-01-02T12:00:00Z"}}}'); 'api/git/trees/abc?recursive=1' = [Text.Encoding]::UTF8.GetBytes("{`"tree`":[$($entries -join ',')]}")
        'raw/abc/skin-studio.ps1' = $lf; 'raw/abc/docs/A.md' = $doc; 'raw/abc/docs/B.md' = [byte[]](1, 2) }
    function Get-Web($url) { , $script:web[$url] }
    $upd = Find-Update $u 'api'; Assert ((@($upd.Files | ForEach-Object { $_.Path }) -join ' ') -eq 'skin-studio.ps1 docs/A.md docs/B.md' -and $upd.What -eq 'Title') 'update: finds changed files only, inside the app folder'
    $bad = ''; try { Install-Update $u 'raw' $upd } catch { $bad = "$_" }; Assert ($bad -like '*damaged*' -and [IO.File]::ReadAllText("$u\skin-studio.ps1") -eq "'old'`r`n" -and -not [IO.File]::Exists("$u\docs\B.md")) 'update: damaged download changes nothing'
    $script:web['raw/abc/docs/B.md'] = $doc
    $lock = [IO.File]::Open("$u\skin-studio.ps1", 'Open', 'Read', 'Read'); $bad = ''; try { Install-Update $u 'raw' $upd } catch { $bad = "$_" } finally { $lock.Dispose() }
    Assert ($bad -like '*old version is back*' -and [IO.File]::ReadAllText("$u\docs\A.md") -eq '# old' -and -not [IO.File]::Exists("$u\docs\B.md")) 'update: rolled back when a file is in use'
    Install-Update $u 'raw' $upd; Assert ([IO.File]::ReadAllText("$u\skin-studio.ps1") -eq "'new'`r`n'b'`r`n" -and -not @((Find-Update $u 'api').Files).Count) 'update: installed, then up to date'
    Assert (@([IO.Directory]::GetFiles("$u\backups", 'skin-studio.ps1', 'AllDirectories') | Where-Object { [IO.File]::ReadAllText($_) -eq "'old'`r`n" }).Count -gt 0) 'update: old version kept in backups'
    $settingsFile = Join-Path $t 'settings.txt'; Assert (Test-AutoUpdate) 'auto update is on by default'
    Save-Settings 'D:\Skins' $true; Set-AutoUpdate $false; Assert (-not (Test-AutoUpdate) -and @([IO.File]::ReadAllLines($settingsFile))[0] -eq 'D:\Skins') 'auto update off keeps the folder'; Set-AutoUpdate $true; Assert (Test-AutoUpdate) 'auto update on again'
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
   <Button x:Name="UpdBtn" DockPanel.Dock="Right" Style="{StaticResource Ghost}" Padding="12,7" Margin="8,0,0,0" VerticalAlignment="Center" ToolTip="Check GitHub for a newer version, and choose if skin studio updates itself">
    <StackPanel Orientation="Horizontal"><TextBlock Style="{StaticResource Icon}" Text="&#xE895;" FontSize="13"/><TextBlock x:Name="UpdLabel" Text="Update"/></StackPanel>
   </Button>
   <Popup x:Name="UpdPopup" PlacementTarget="{Binding ElementName=UpdBtn}" Placement="Bottom" VerticalOffset="6" StaysOpen="False" AllowsTransparency="True">
    <Border Background="#26212E" BorderBrush="#4A4058" BorderThickness="1" CornerRadius="10" Padding="16" Width="350" TextElement.Foreground="#F2EEF6">
     <StackPanel>
      <TextBlock x:Name="UpdText" TextWrapping="Wrap" FontSize="13" Foreground="#F2EEF6"/>
      <Button x:Name="UpdGo" Margin="0,12,0,0" HorizontalAlignment="Left" Visibility="Collapsed"/>
      <CheckBox x:Name="UpdAuto" Margin="0,14,0,0" Content="Update automatically when skin studio starts" ToolTip="Downloads changed files from github.com/FirdausYudha/Osu-Skin-Studio. Your skins and settings are not touched, and the old version is kept in the backups folder."/>
     </StackPanel>
    </Border>
   </Popup>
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
       <Button x:Name="SkinsRefresh" DockPanel.Dock="Right" Style="{StaticResource Ghost}" Padding="8,3" Margin="0,0,4,0" ToolTip="Look for new and removed skins (F5). This also happens by itself when you come back to this window." AutomationProperties.Name="Refresh skins">
        <TextBlock Style="{StaticResource Icon}" Text="&#xE72C;" FontSize="11" Margin="0"/>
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
    $n = $script:over.Count + [int][bool]$script:maniaFrom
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
    if ($script:cat -eq 'Mania') { Add-ManiaHead }
    [void]$ElemList.Children.Add((New-TileGrid $CATALOG[$script:cat]))
    if ($script:cat -ne 'Mania') { return }
    $h = New-Text 'Hitsounds osu!mania plays' 13 '#CFC8D8' 'SemiBold'; $h.Margin = [Windows.Thickness]::new(2, 8, 0, 4)
    $n = New-Text 'The same files as in Hitsounds, so a change here also changes osu!. Notes and the start of hold notes play them. Sliderslide only sounds on maps converted from osu!.' 11 '#8F86A0'
    $n.TextWrapping = 'Wrap'; $n.Margin = [Windows.Thickness]::new(2, 0, 0, 10)
    [void]$ElemList.Children.Add($h); [void]$ElemList.Children.Add($n); [void]$ElemList.Children.Add((New-TileGrid $MANIA_SOUNDS))
}

function Show-Candidates {
    if ($script:selKeys.Count -gt 1) { Show-MultiCandidates; return }
    $SelTitle.ToolTip = $null
    $CandList.Children.Clear()
    $k = $script:selKey
    $SelTitle.Text = $k
    $ImportBtn.IsEnabled = $true
    $ResetBtn.IsEnabled = $script:over.ContainsKey($k)
    if ($maniaKeys.Contains("$k")) { $t = New-Text (Get-ManiaHint $k) 11 '#A79FB3'; $t.TextWrapping = 'Wrap'; $t.Margin = [Windows.Thickness]::new(2, 0, 2, 10); [void]$CandList.Children.Add($t) }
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

    $any = $false; $cq = $CandSearch.Text.Trim().ToLowerInvariant(); $isImage = -not (Test-Sound $k)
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
        $use.Add_Click({ param($s) if ($s.Tag.Dir -eq (Get-SourceDir $script:selKey)) { Reset-Selected } else { Set-Override $script:selKey $s.Tag.Files $s.Tag.Label } })
        [Windows.Controls.DockPanel]::SetDock($use, 'Right'); [void]$row.Children.Add($use)
        $all = [Windows.Controls.Button]::new(); $all.Content = 'All'; $all.Style = $win.Resources['Ghost']
        $all.Padding = [Windows.Thickness]::new(12, 6, 12, 6); $all.Margin = [Windows.Thickness]::new(0, 0, 6, 0)
        $all.Tag = $d; $all.ToolTip = if ($script:cat -eq 'Mania') { if ($isImage) { "Use this skin's whole mania look: every image and its [Mania] settings for each key count" } else { 'Use every mania hitsound this skin has' } } else { "Use every $($script:cat) element this skin has, not just this one" }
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
                    foreach ($h in $s.Tag.Have) { if ($s.Tag.Dir -eq (Get-SourceDir $h.K)) { [void]$script:over.Remove($h.K) } else { Set-Override $h.K $h.F "from $($s.Tag.Skin)" -Quiet } }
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
        if ($g -eq 'Mania') { if ($missing.Count -eq $maniaKeys.Count) { continue }; $missing = @($missing | Where-Object { $_ -notlike 'mania-note?T' }) }   # no mania at all is fine, and osu! makes missing hold ends from the start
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
    if ($maniaKeys.Contains("$key")) { $files = ConvertTo-ManiaNames $key $files }
    $script:over[$key] = @{ Files = @($files); Label = $label }
    if (-not $Quiet) { Update-All }
}

# take every element of the current group that this skin has (e.g. all hitsounds from one skin)
function Use-Group($skin) {
    if ($script:cat -eq 'Mania' -and -not (Test-Sound $script:selKey)) { Use-ManiaSet $skin; return }
    $n = 0
    foreach ($k in $(if ($script:cat -eq 'Mania') { $MANIA_SOUNDS } else { $CATALOG[$script:cat] })) {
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
    $script:over.Clear(); $script:maniaFrom = $null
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
    $script:maniaInis = @{}; $script:mPics = @{}
    if ($script:maniaFrom -and $script:maniaFrom.Src -eq $dir) { $script:maniaFrom = $null }
    if ($script:maniaFrom) { Set-ManiaLines (Get-ManiaLines ([IO.File]::ReadAllLines((Join-Path $script:maniaFrom.Dir 'skin.ini')))) }   # a look you took stays, like other changes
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
    if ((Get-ViewGroup) -eq 'Mania') { Start-ManiaGame; return }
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
    if ($g -and $g.Mania) { if ($src -in 'L', 'R') { $c = Get-ManiaMouseColumn; if ($c -ge 0) { if ($g.Mouse -ge 0) { Release-Mania $g.Mouse }; $g.Mouse = $c; Press-Mania $c } }; return }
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

function Release-Game($src) { if ($script:g -and $script:g.Mania) { if ($script:g.Mouse -ge 0) { Release-Mania $script:g.Mouse; $script:g.Mouse = -1 } } elseif ($script:g) { [void]$script:g.Held.Remove($src) } }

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
function New-GScore($text, $x, $y, [switch]$Right, [switch]$Bottom, $k = 0.42, $imgs = $script:g.Img) {
    $map = @{ '.' = 'score-dot'; '%' = 'score-percent'; 'x' = 'score-x' }
    $glyphs = @(foreach ($ch in $text.ToCharArray()) { $n = if ($map.ContainsKey([string]$ch)) { $map[[string]$ch] } else { "score-$ch" }; $imgs[$n] })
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
    if ($g.Mania) { Step-Mania; return }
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

# ---------- osu!mania (UI) ----------

# top of the Mania group: key count, where the look comes from, and the stage settings of that key count
function Add-ManiaHead {
    $head = [Windows.Controls.StackPanel]::new(); $head.Margin = [Windows.Thickness]::new(2, 0, 0, 10)
    $row = [Windows.Controls.WrapPanel]::new()
    $lbl = New-Text 'Key count' 12 '#A79FB3'; $lbl.Margin = [Windows.Thickness]::new(0, 0, 10, 8); $lbl.VerticalAlignment = 'Center'; [void]$row.Children.Add($lbl)
    foreach ($k in $MANIA_KEYS) {
        $rb = [Windows.Controls.RadioButton]::new(); $rb.GroupName = 'maniaKeys'; $rb.Content = "${k}K"; $rb.Tag = $k; $rb.IsChecked = $k -eq $script:maniaK
        $rb.Add_Checked({ param($s) $script:maniaK = [int]$s.Tag; Show-List; if ($script:selKey) { Show-Candidates }; Update-Preview })
        [void]$row.Children.Add($rb)
    }
    [void]$head.Children.Add($row)
    $hint = New-Text "Changed notes, keys and stage parts apply to every key count. The key count picks what the preview shows and which settings you edit. To take a skin's complete mania look with its settings, click any part, then All next to that skin." 11 '#8F86A0'
    $hint.TextWrapping = 'Wrap'; $hint.Margin = [Windows.Thickness]::new(0, 0, 0, 10); [void]$head.Children.Add($hint)

    $row = [Windows.Controls.WrapPanel]::new()
    $b = [Windows.Controls.Button]::new(); $b.Style = $win.Resources['Ghost']; $b.Padding = [Windows.Thickness]::new(14, 8, 14, 8)
    $b.Content = "$(if ($script:maniaOpen) { 'Hide' } else { 'Show' }) stage settings for $($script:maniaK)K"
    $b.Add_Click({ $script:maniaOpen = -not $script:maniaOpen; Show-List })
    [void]$row.Children.Add($b)
    $md = [Windows.Controls.Button]::new(); $md.Style = $win.Resources['Ghost']; $md.Padding = [Windows.Thickness]::new(14, 8, 14, 8); $md.Margin = [Windows.Thickness]::new(8, 0, 0, 0)
    $md.Content = 'Mania module'; $md.ToolTip = 'Step-by-step guide to every osu!mania part, hitsound and setting'
    $md.Add_Click({ Start-Process 'https://github.com/FirdausYudha/Osu-Skin-Studio/blob/main/docs/MODULE-MANIA.md' })
    [void]$row.Children.Add($md)
    if ($script:maniaFrom) {
        $t = New-Text "Mania look from $($script:maniaFrom.Name)" 12 '#FF85BC'; $t.VerticalAlignment = 'Center'; $t.Margin = [Windows.Thickness]::new(14, 0, 10, 0)
        $u = [Windows.Controls.Button]::new(); $u.Style = $win.Resources['Ghost']; $u.Padding = [Windows.Thickness]::new(12, 8, 12, 8); $u.Content = 'Undo'; $u.ToolTip = "Back to the base skin's own mania look and settings"
        $u.Add_Click({ Undo-ManiaSet; Update-All; $Status.Text = "Back to the base skin's own mania look." })
        [void]$row.Children.Add($t); [void]$row.Children.Add($u)
    }
    [void]$head.Children.Add($row)
    if ($script:maniaOpen) { Add-ManiaForm $head }
    [void]$ElemList.Children.Add($head)
}

function Add-ManiaForm($panel) {
    $grid = [Windows.Controls.WrapPanel]::new(); $grid.Margin = [Windows.Thickness]::new(0, 10, 0, 0)
    foreach ($f in $MANIA_FIELDS) {
        $cell = [Windows.Controls.StackPanel]::new(); $cell.Orientation = 'Horizontal'; $cell.Margin = [Windows.Thickness]::new(0, 0, 12, 8); $cell.ToolTip = $f.H
        $lbl = New-Text $f.L 12 '#E6E0EC'; $lbl.Width = 128; $lbl.VerticalAlignment = 'Center'
        $box = [Windows.Controls.TextBox]::new(); $box.Width = 112; $box.Text = Get-ManiaField $f; $box.Tag = $f.D; $box.DataContext = $f
        [Windows.Automation.AutomationProperties]::SetName($box, $f.L)
        $box.Add_TextChanged({ param($s) Set-ManiaField $s.DataContext $s.Text.Trim(); Update-Preview })
        [void]$cell.Children.Add($lbl); [void]$cell.Children.Add($box)
        $sw = [Windows.Controls.Border]::new(); $sw.Width = 26; $sw.Height = 26; $sw.Margin = [Windows.Thickness]::new(8, 0, 0, 0)
        if ($f.Color) {
            $sw.Style = $win.Resources['Swatch']; $sw.Width = 26; $sw.Height = 26; $sw.DataContext = $box
            $c = Get-ManiaColor @{ x = $box.Text } 'x' $f.D; Set-Swatch $sw ('#{0:X2}{1:X2}{2:X2}' -f $c.R, $c.G, $c.B)
            $sw.Add_MouseLeftButtonUp({
                    param($s)
                    if (-not (Select-Color $s)) { return }
                    $c = Get-Col $s; $old = @($s.DataContext.Text -split '\s*,\s*')
                    $s.DataContext.Text = "$($c.R),$($c.G),$($c.B)$(if ($old.Count -gt 3) { ",$($old[3])" })"   # keeps the transparency
                })
        }
        [void]$cell.Children.Add($sw); [void]$grid.Children.Add($cell)
    }
    [void]$panel.Children.Add($grid)
}

function Undo-ManiaSet {
    if (-not $script:maniaFrom) { return }
    $script:maniaFrom = $null
    $p = if ($script:baseDir) { Join-Path $script:baseDir 'skin.ini' }
    Set-ManiaLines $(if ($p -and [IO.File]::Exists($p)) { Get-ManiaLines ([IO.File]::ReadAllLines($p)) })
}

# one skin's complete mania look: every image, wherever its skin.ini points, plus its settings for each key count
function Use-ManiaSet($skin) {
    foreach ($k in $CATALOG['Mania']) { [void]$script:over.Remove($k) }
    if ($skin.FullName -eq $script:baseDir) { Undo-ManiaSet; Update-All; $Status.Text = "Using $($skin.Name)'s own mania look."; return }
    $dir = New-WorkDir; Copy-ManiaSet $skin.FullName $dir
    $script:maniaFrom = @{ Dir = $dir; Src = $skin.FullName; Name = $skin.Name }
    Set-ManiaLines (Get-ManiaLines ([IO.File]::ReadAllLines((Join-Path $dir 'skin.ini'))))
    Update-All
    $n = @((Get-DirMania $dir).Keys).Count
    $msg = "Took the whole mania look from $($skin.Name): images and $(if ($n) { "settings for $n key count(s)" } else { 'no settings (it has none)' })."
    $v = 0.0; if ([double]::TryParse((Get-Ini 'Version'), 'Float', [Globalization.CultureInfo]::InvariantCulture, [ref]$v) -and $v -lt 2.5) { $msg += " Set Version to 2.5 or higher in the skin.ini tab: this skin uses $v and some mania settings need 2.5." }
    $Status.Text = $msg
}

# ---------- osu!mania preview ----------
# sizes follow osu!: the field is 480 units high, skin pixels are 0.625 units, the preview shows the full height
$MU = 190 / 480

# an element's picture for one column: Bmp = $null when it's hidden, nothing when the skin doesn't have it
function Get-ManiaImage($key, [int]$col = -1, [switch]$Best) {
    $files = @(Get-Current $key $col); if (-not $files.Count) { return }
    $fr = @(Get-Frames $files $key); if ($fr.Count) { $files = $fr }
    $f = if ($Best) { Get-Thumb $files } else { $files[0] }
    if (-not $script:mPics.ContainsKey($f)) {
        $b = Read-Bitmap $f
        $script:mPics[$f] = if ($b.PixelWidth -le 2 -and $b.PixelHeight -le 2) { @{ Bmp = $null } } else { @{ Bmp = $b; Scale = $(if ($f -like '*@2x.png') { 0.5 } else { 1 }) } }
    }
    $script:mPics[$f]
}

# light images are added onto the background: premultiplied colour with no alpha does exactly that
function Get-Additive($img, $tint) {
    if (-not $img -or -not $img.Bmp) { return $img }
    $b = if ($tint) { Get-Tinted $img.Bmp $tint -Multiply } else { $img.Bmp }
    $b = [Windows.Media.Imaging.FormatConvertedBitmap]::new($b, [Windows.Media.PixelFormats]::Pbgra32, $null, 0)
    $stride = $b.PixelWidth * 4; $px = [byte[]]::new($stride * $b.PixelHeight); $b.CopyPixels($px, $stride, 0)
    [Px]::NoAlpha($px)
    @{ Bmp = [Windows.Media.Imaging.BitmapSource]::Create($b.PixelWidth, $b.PixelHeight, 96, 96, [Windows.Media.PixelFormats]::Pbgra32, $null, $px, $stride); Scale = $img.Scale }
}

function Clear-ManiaFx { if ($script:mAssets -and $script:mAssets.Fx) { foreach ($pool in $script:mAssets.Fx.Values) { foreach ($p in $pool) { $p.Dispose() } }; $script:mAssets.Fx = $null } }

# everything the stage needs, loaded once until the skin or the key count changes
function Get-ManiaAssets {
    $k = [int]$script:maniaK
    $sig = "$k|$($script:baseDir)|$(if ($script:maniaFrom) { $script:maniaFrom.Dir })|" + (($script:over.Keys | Sort-Object | ForEach-Object { "$_=$($script:over[$_].Files -join ',')" }) -join ';') + '|' + ($script:ini -join "`n")
    if ($script:mAssets -and $script:mAssets.Sig -eq $sig) { return $script:mAssets }
    $ini = (Read-ManiaIni $script:ini)[$k]; if (-not $ini) { $ini = @{} }
    $one = { param($n, $d) @(Get-ManiaNums $ini $n 1 $d)[0] }
    $lay = Get-ManiaLayout $k $ini['SpecialStyle']
    $wid = @(Get-ManiaNums $ini 'ColumnWidth' $k 30); $gap = @(Get-ManiaNums $ini 'ColumnSpacing' $k 0); $line = @(Get-ManiaNums $ini 'ColumnLineWidth' ($k + 1) 2)
    if ($k -ge 10) { $gap[$k / 2 - 1] += & $one 'StageSeparation' 40 }
    $gap[$k - 1] = 0
    $total = 0.0; for ($i = 0; $i -lt $k; $i++) { $total += $wid[$i] + $gap[$i] }
    $noteW = & $one 'WidthForNoteHeightScale' 0; if ($noteW -le 0) { $noteW = ($wid | Measure-Object -Minimum).Minimum }
    $v = 0.0; $new = -not [double]::TryParse((Get-Ini 'Version'), 'Float', [Globalization.CultureInfo]::InvariantCulture, [ref]$v) -or $v -ge 2.5
    if (-not (Get-Ini 'Version')) { $new = $false }
    $nw = @(Get-ManiaNums $ini 'LightingNWidth' $k 0); $lw = @(Get-ManiaNums $ini 'LightingLWidth' $k 0)
    $lightN = Get-Additive (Get-ManiaImage 'lightingN' -Best); $lightL = Get-Additive (Get-ManiaImage 'lightingL' -Best); $light = Get-ManiaImage 'mania-stage-light'
    $x = 150 - $total * $MU / 2; $left = $x; $tints = @{}; $same = @{}
    # columns of the same type usually share files: load each picture once
    $load = { param($key, $c) $id = @(Get-Current $key $c) -join '|'; if (-not $id) { return }; if (-not $same.ContainsKey($id)) { $same[$id] = Get-ManiaImage $key $c }; $same[$id] }
    $cols = @(for ($i = 0; $i -lt $k; $i++) {
            $t = $lay[$i]; $w = $wid[$i] * $MU
            $lc = Get-ManiaColor $ini "ColourLight$($i + 1)" '55,255,255'; if (-not $tints.ContainsKey("$lc")) { $tints["$lc"] = Get-Additive $light $lc }
            $n = & $load "mania-note$t" $i; $h = & $load "mania-note${t}H" $i; $tl = & $load "mania-note${t}T" $i
            if (-not $h) { $h = $n }
            @{ T = "$t"; X = $x; W = $w; Note = $n; Head = $h; Body = (& $load "mania-note${t}L" $i); Tail = $(if ($tl) { $tl } else { $h }); Key = (& $load "mania-key$t" $i); KeyD = (& $load "mania-key${t}D" $i)
                Light = $tints["$lc"]; LightC = $lc; Back = (Get-ManiaColor $ini "Colour$($i + 1)" '0,0,0,255'); Line = $line[$i] * $MU
                NK = $(if ($nw[$i] -gt 0) { $nw[$i] } else { $wid[$i] }) / 30; LK = $(if ($lw[$i] -gt 0) { $lw[$i] } else { $wid[$i] }) / 30 }
            $x += $w + $gap[$i] * $MU
        })
    $hits = @{}; foreach ($h in '300g', '300', '200', '100', '50', '0') { $hits[$h] = Get-ManiaImage "mania-hit$h" -Best }
    $digits = @{}; foreach ($d in 0..9) { $digits["score-$d"] = Get-SkinImage "score-$d" }
    Clear-ManiaFx
    $script:mAssets = @{ Sig = $sig; K = $k; Cols = $cols; L = $left; W = $total * $MU; NoteW = $noteW * $MU; FlipTail = $new -and $ini['NoteFlipWhenUpsideDownT'] -ne '0'
        Hit = (& $one 'HitPosition' 402) * $MU; LightY = (& $one 'LightPosition' 413) * $MU; ScoreY = (& $one 'ScorePosition' 300) * $MU; ComboY = (& $one 'ComboPosition' 111) * $MU
        Under = $ini['KeysUnderNotes'] -eq '1'; Judge = $ini['JudgementLine'] -ne '0'; JudgeC = (Get-ManiaColor $ini 'ColourJudgementLine' '255,255,255'); LineC = (Get-ManiaColor $ini 'ColourColumnLine' '255,255,255,255')
        Hint = (Get-ManiaImage 'mania-stage-hint'); SideL = (Get-ManiaImage 'mania-stage-left'); SideR = (Get-ManiaImage 'mania-stage-right'); Bottom = (Get-ManiaImage 'mania-stage-bottom')
        LightN = $lightN; LightL = $lightL; Hits = $hits; Img = $digits; Fx = $null }   # sounds load when you start playing
    $script:mAssets
}

# a stretched picture, or a plain rectangle standing in for osu!'s default; nothing when the element is hidden
function Add-ManiaPart($img, $x, $y, $w, $h, [int]$z, $standIn) {
    if ($img) { if (-not $img.Bmp) { return }; $e = [Windows.Controls.Image]::new(); $e.Source = $img.Bmp; $e.Stretch = 'Fill' }
    elseif ($standIn) { $e = [Windows.Shapes.Rectangle]::new(); $e.Fill = $standIn; $e.RadiusX = 1; $e.RadiusY = 1 }
    else { return }
    $e.Width = [math]::Max(0.0, $w); $e.Height = [math]::Max(0.0, $h)
    [Windows.Controls.Canvas]::SetLeft($e, $x); [Windows.Controls.Canvas]::SetTop($e, $y); [Windows.Controls.Panel]::SetZIndex($e, $z); [void]$Preview.Children.Add($e); $e
}

function Get-ManiaHeight($img) { $img.Bmp.PixelHeight * $img.Scale * 0.625 * $MU }

# draws the empty stage; returns the parts that change while playing, one per column
function Add-ManiaStage($m) {
    $keyZ = if ($m.Under) { 20 } else { 40 }   # notes are at 30
    $up = @(); $down = @(); $light = @(); $flashN = @(); $flashL = @()
    foreach ($c in $m.Cols) {
        [void](Add-ManiaPart $null $c.X 0 $c.W 190 1 (New-Brush $c.Back))
        if ($c.Line -gt 0) { [void](Add-ManiaPart $null ($c.X - $c.Line * 0.37) 0 ($c.Line * 0.74) 190 4 (New-Brush $m.LineC)) }
        $sh = if ($c.Light -and $c.Light.Bmp) { Get-ManiaHeight $c.Light } else { 70 * $MU }
        $fade = [Windows.Media.LinearGradientBrush]::new((New-Argb 0 $c.LightC), (New-Argb 120 $c.LightC), 90)
        $e = Add-ManiaPart $c.Light $c.X ($m.LightY - $sh) $c.W $sh 5 $fade; if ($e) { $e.Opacity = 0 }; $light += , $e
        foreach ($d in $false, $true) {
            $img = if ($d) { $c.KeyD } else { $c.Key }
            $kh = if ($img -and $img.Bmp) { Get-ManiaHeight $img } else { 67 * $MU }
            $e = Add-ManiaPart $img $c.X (190 - $kh) $c.W $kh $keyZ (B $(if ($d) { '#8A7FA0' } else { '#4A4058' }))
            if ($d) { if ($e) { $e.Visibility = 'Hidden' }; $down += , $e } else { $up += , $e }
        }
        foreach ($p in @(@{ I = $m.LightN; K = $c.NK }, @{ I = $m.LightL; K = $c.LK; Hold = $true })) {
            $e = $null
            if ($p.I -and $p.I.Bmp) { $w = $p.I.Bmp.PixelWidth * $p.I.Scale * 0.625 * $MU * $p.K; $h = (Get-ManiaHeight $p.I) * $p.K; $e = Add-ManiaPart $p.I ($c.X + $c.W / 2 - $w / 2) ($m.Hit - $h / 2) $w $h 50; $e.Opacity = 0 }
            if ($p.Hold) { $flashL += , $e } else { $flashN += , $e }
        }
    }
    $last = $m.Cols[$m.Cols.Count - 1]; if ($last.Line -gt 0) { [void](Add-ManiaPart $null ($last.X + $last.W) 0 ($last.Line * 0.74) 190 4 (New-Brush $m.LineC)) }
    $hh = if ($m.Hint -and $m.Hint.Bmp) { $m.Hint.Bmp.PixelHeight * $m.Hint.Scale * 0.9 * $MU } else { 8 * $MU }
    [void](Add-ManiaPart $m.Hint $m.L ($m.Hit - $hh / 2) $m.W $hh 10 (B '#80FFFFFF'))
    if ($m.Judge) { [void](Add-ManiaPart $null $m.L ($m.Hit - 0.3) $m.W 0.6 11 (New-Brush $m.JudgeC)) }
    foreach ($s in 'L', 'R') {
        $img = $m["Side$s"]; if (-not $img -or -not $img.Bmp) { continue }
        $w = $img.Bmp.PixelWidth * $img.Scale * 0.625 * $MU
        [void](Add-ManiaPart $img $(if ($s -eq 'L') { $m.L - $w } else { $m.L + $m.W }) 0 $w 190 3)
    }
    if ($m.Bottom -and $m.Bottom.Bmp) { $w = $m.Bottom.Bmp.PixelWidth * $m.Bottom.Scale * 0.625 * $MU; $h = Get-ManiaHeight $m.Bottom; [void](Add-ManiaPart $m.Bottom (150 - $w / 2) (190 - $h) $w $h 60) }
    @{ Up = $up; Down = $down; Light = $light; FlashN = $flashN; FlashL = $flashL }
}

# a note, or a hold note with -Hold: body, then tail and head on top
function New-ManiaNote($m, [int]$col, [switch]$Hold) {
    $c = $m.Cols[$col]; $stand = B $(switch ($c.T) { '1' { '#F2EEF6' } '2' { '#5DB7FF' } default { '#FFD34E' } })
    $size = { param($i) if ($i -and $i.Bmp) { $i.Bmp.PixelHeight / $i.Bmp.PixelWidth * $m.NoteW } else { $m.NoteW * 0.4 } }
    $n = @{ C = $col; Body = $null; Tail = $null }
    $head = if ($Hold) { $c.Head } else { $c.Note }
    if ($Hold) {
        $n.Body = Add-ManiaPart $c.Body $c.X 0 $c.W 0 29 (B '#A0A79FB3')
        $n.TailH = & $size $c.Tail
        $n.Tail = Add-ManiaPart $c.Tail $c.X 0 $c.W $n.TailH 30 $stand
        if ($n.Tail -and $m.FlipTail) { $n.Tail.RenderTransformOrigin = [Windows.Point]::new(0.5, 0.5); $n.Tail.RenderTransform = [Windows.Media.ScaleTransform]::new(1, -1) }
    }
    $n.HeadH = & $size $head
    $n.Head = Add-ManiaPart $head $c.X 0 $c.W $n.HeadH 31 $stand
    $n
}

# $y = bottom of the (head) note, $top = bottom of the tail; parts above the stage stay hidden
function Move-ManiaNote($n, $y, $top) {
    if ($n.Head) { [Windows.Controls.Canvas]::SetTop($n.Head, $y - $n.HeadH); $n.Head.Visibility = if ($y -gt 0) { 'Visible' } else { 'Hidden' } }
    if ($n.Tail) { [Windows.Controls.Canvas]::SetTop($n.Tail, $top - $n.TailH); $n.Tail.Visibility = if ($top -gt 0) { 'Visible' } else { 'Hidden' } }
    if ($n.Body) { $b0 = [math]::Max(0.0, $top - $n.TailH / 2); [Windows.Controls.Canvas]::SetTop($n.Body, $b0); $n.Body.Height = [math]::Max(0.0, $y - $n.HeadH / 2 - $b0) }   # ponytail: always stretched; NoteBodyStyle's repeat modes only show in osu!
}

# combo number centred on the stage, from the skin's score digits
function Add-ManiaCombo($m, [int]$combo) {
    $els = @(New-GScore "$combo" 0 $m.ComboY -k (0.625 * $MU) -imgs $m.Img)
    $w = 0.0; foreach ($e in $els) { $w = [math]::Max($w, [Windows.Controls.Canvas]::GetLeft($e) + $(if ([double]::IsNaN($e.Width)) { $e.DesiredSize.Width } else { $e.Width })) }
    foreach ($e in $els) { [Windows.Controls.Canvas]::SetLeft($e, [Windows.Controls.Canvas]::GetLeft($e) + 150 - $w / 2); [Windows.Controls.Canvas]::SetTop($e, $m.ComboY - $(if ([double]::IsNaN($e.Height)) { $e.DesiredSize.Height } else { $e.Height }) / 2) }
    $els
}

function Add-ManiaBurst($m, $res) {
    $img = $m.Hits["$res"]
    if ($img) { if (-not $img.Bmp) { return }; $e = New-GEl $img (0.625 * $MU) 70 }
    else {
        $t = New-Text $(if ("$res" -eq '300g') { 'MAX' } elseif ("$res" -eq '0') { 'MISS' } else { "$res" }) 11 $(switch ("$res") { '300g' { '#FFE066' } '300' { '#FFC94D' } '200' { '#7CE38B' } '100' { '#5DB7FF' } '50' { '#B3A9C4' } default { '#FF6B81' } }) 'Bold'
        $t.Width = 60; $t.Height = 15; $t.TextAlignment = 'Center'; $t.RenderTransformOrigin = [Windows.Point]::new(0.5, 0.5); $t.RenderTransform = [Windows.Media.ScaleTransform]::new(1, 1)
        [Windows.Controls.Panel]::SetZIndex($t, 70); [void]$Preview.Children.Add($t); $e = $t
    }
    Move-GEl $e 150 $m.ScoreY; $e
}

# the still preview: notes, a hold note and a pressed column, arranged to show the selected element
function Show-PvMania($sk) {
    if ($sk -in 'comboburst-mania', 'mania-warningarrow') { Add-PvFit $sk 150 95 290 180; return }
    $m = Get-ManiaAssets; $k = $m.K; $types = @($m.Cols | ForEach-Object { $_.T })
    $s = Add-ManiaStage $m
    $col = -1
    if ($sk -match '^mania-(key|note)([12S])(\w?)$') {
        $part = $Matches[3]; $col = [array]::IndexOf($types, $Matches[2].ToUpper())
        if ($col -lt 0) { $t = Add-PvText "${k}K has no such`ncolumn. Try 5K or 7K." 6 6 9 '#FFFFFF'; $t.Background = B '#CC17141C'; [Windows.Controls.Panel]::SetZIndex($t, 80) }
    }
    $hold = if ($col -ge 0 -and $part -in 'H', 'L', 'T') { $col } else { [math]::Min(1.0, $k - 1) }
    $press = if ($col -ge 0 -and $part -eq 'D') { $col } elseif ($sk -in 'mania-stage-light', 'lightingN', 'lightingL') { 0 } else { -1 }
    $hp = $m.Hit
    for ($i = 0; $i -lt $k; $i++) {
        if ($i -eq $hold) { Move-ManiaNote (New-ManiaNote $m $i -Hold) ($hp * 0.78) ($hp * 0.4) }
        else { foreach ($y in @((0.9, 0.3), (0.62, 0.12), (0.5, 0.2), (0.74, 0.35))[$i % 4]) { if ($i -ne $press) { Move-ManiaNote (New-ManiaNote $m $i) ($hp * $y) 0 } } }
    }
    if ($press -ge 0) {
        if ($s.Up[$press]) { $s.Up[$press].Visibility = 'Hidden' }; if ($s.Down[$press]) { $s.Down[$press].Visibility = 'Visible' }; if ($s.Light[$press]) { $s.Light[$press].Opacity = 1 }
        $fl = if ($sk -eq 'lightingL') { $s.FlashL } else { $s.FlashN }
        if ($sk -like 'lighting*' -and $fl[$press]) { $fl[$press].Opacity = 1 }
    }
    if ($sk -match '^mania-hit(\w+)$') { [void](Add-ManiaBurst $m $Matches[1]) } elseif ($col -lt 0 -and $press -lt 0) { [void](Add-ManiaBurst $m '300g') }
    [void](Add-ManiaCombo $m 127)
}

# ---------- osu!mania play mode ----------

# osu!'s default keys: the home row from the middle out, space for the middle column; above 9K it plays itself
function Get-ManiaPlayKeys([int]$k) {
    if ($k -gt 9) { return @() }
    $h = [int][math]::Floor($k / 2); $l = 'A', 'S', 'D', 'F'; $r = 'J', 'K', 'L', 'Oem1'
    @(if ($h) { $l[(4 - $h)..3] }) + @(if ($k % 2) { 'Space' }) + @(if ($h) { $r[0..($h - 1)] })
}

function Start-ManiaGame {
    Set-GPace $PaceSlider.Value
    Stop-PreviewAnim; $Preview.Children.Clear(); $script:apScale = $null
    $m = Get-ManiaAssets; $keys = @(Get-ManiaPlayKeys $m.K)
    if (-not $m.Fx) { $m.Fx = @{ hit = (New-FxPool 'normal-hitnormal' 6); break = (New-FxPool 'combobreak' 1) } }
    $g = @{ Mania = $m; Keys = $keys; Auto = -not $keys.Count; Sw = [Diagnostics.Stopwatch]::StartNew(); Rnd = [Random]::new(); LastStep = -100.0; NextT = $G_PREEMPT + 500
        Notes = [Collections.Generic.List[object]]::new(); Free = [double[]]::new($m.K); Held = [bool[]]::new($m.K); HitAt = [double[]]::new($m.K); Mouse = -1
        Burst = $null; BurstAt = 0.0; Combo = 0; ComboEls = @(); ComboShown = -1; Fx = $m.Fx; FxI = @{}; Status = $Status.Text; Tip = $PvBox.ToolTip }
    for ($i = 0; $i -lt $m.K; $i++) { $g.HitAt[$i] = -1000 }
    $g.Stage = Add-ManiaStage $m
    $script:g = $g
    $PvBox.ToolTip = $null; [void]$win.Focus()
    $names = ($keys | ForEach-Object { if ($_ -eq 'Oem1') { ';' } else { $_ } }) -join ' '
    $Status.Text = if ($g.Auto) { "Play mode: $($m.K)K plays itself here. Move the mouse out to stop." } else { "Play mode, $($m.K)K: press $names (or click a column) and hold the long notes. Move the mouse out to stop." }
    [Windows.Media.CompositionTarget]::add_Rendering($script:gFrame)
}

function Set-ManiaResult($res, $now) {
    $g = $script:g
    if ($g.Burst) { $Preview.Children.Remove($g.Burst) }
    $g.Burst = Add-ManiaBurst $g.Mania $res; $g.BurstAt = $now
    if ("$res" -eq '0') { Break-GCombo } else { $g.Combo++ }
}

# osu!mania's timing windows at overall difficulty 5
function Get-ManiaResult($dt) { $a = [math]::Abs($dt); if ($a -le 16) { '300g' } elseif ($a -le 49) { '300' } elseif ($a -le 82) { '200' } elseif ($a -le 112) { '100' } elseif ($a -le 136) { '50' } else { '0' } }

function Press-Mania([int]$c) {
    $g = $script:g; if ($g.Held[$c]) { return }
    $g.Held[$c] = $true; $now = $g.Sw.Elapsed.TotalMilliseconds
    Play-Fx 'hit'   # like osu!mania, a key always sounds
    $n = $null; foreach ($x in $g.Notes) { if ($x.C -eq $c -and $x.State -eq 'wait') { $n = $x; break } }
    if (-not $n) { return }
    $dt = $now - $n.T; if ($dt -lt -173) { return }   # too early to count
    $res = Get-ManiaResult $dt
    if ($res -ne '0') { $g.HitAt[$c] = $now }
    if ($n.End -and $res -ne '0') { $n.State = 'hold'; $n.Dt = [math]::Abs($dt); $g.Combo++; return }   # judged when you let go
    $n.State = if ($res -eq '0') { 'miss' } else { 'gone' }
    Set-ManiaResult $res $now
}

function Release-Mania([int]$c) {
    $g = $script:g; if (-not $g.Held[$c]) { return }
    $g.Held[$c] = $false; $now = $g.Sw.Elapsed.TotalMilliseconds
    foreach ($n in $g.Notes) { if ($n.C -eq $c -and $n.State -eq 'hold') { Complete-ManiaHold $n $now; break } }
}

function Complete-ManiaHold($n, $now) {
    $res = Get-ManiaResult ([math]::Max([double]$n.Dt, [math]::Abs($now - $n.End) / 1.5))   # letting go is judged more kindly
    $n.State = if ($res -eq '0') { 'miss' } else { $script:g.HitAt[$n.C] = $now; 'gone' }
    Set-ManiaResult $res $now
}

# one frame of mania play mode
function Step-Mania {
    $g = $script:g; $m = $g.Mania
    $now = $g.Sw.Elapsed.TotalMilliseconds
    if ($now - $g.LastStep -lt 15) { return }
    $g.LastStep = $now
    while ($now -ge $g.NextT - $G_PREEMPT) {
        $t = $g.NextT; $free = @(0..($m.K - 1) | Where-Object { $g.Free[$_] -le $t })
        $count = if ($m.K -ge 4 -and $g.Rnd.NextDouble() -lt 0.25) { 2 } else { 1 }
        foreach ($c in @($free | Sort-Object { $g.Rnd.Next() } | Select-Object -First $count)) {
            $hold = $g.Rnd.NextDouble() -lt 0.2
            $n = New-ManiaNote $m $c -Hold:$hold
            $n.T = $t; $n.End = if ($hold) { $t + $G_GAP * (1 + $g.Rnd.Next(2)) } else { $null }; $n.State = 'wait'; $n.Dt = 0.0
            $g.Free[$c] = $(if ($hold) { $n.End } else { $t }) + $G_GAP * 0.45; $g.Notes.Add($n)
        }
        $g.NextT += $G_GAP * 0.5
    }
    if ($g.Auto) {
        foreach ($n in @($g.Notes)) {
            if ($n.State -eq 'wait' -and $now -ge $n.T) { $g.Held[$n.C] = $false; Press-Mania $n.C } elseif ($n.State -eq 'hold' -and $now -ge $n.End) { Release-Mania $n.C }
        }
    }
    for ($i = $g.Notes.Count - 1; $i -ge 0; $i--) {
        $n = $g.Notes[$i]
        if ($n.State -eq 'wait' -and $now - $n.T -gt 136) { $n.State = 'miss'; Set-ManiaResult '0' $now }
        elseif ($n.State -eq 'hold' -and $now - $n.End -gt 150) { Complete-ManiaHold $n $now }
        $y = $m.Hit * (1 - ($n.T - $now) / $G_PREEMPT); $top = if ($n.End) { $m.Hit * (1 - ($n.End - $now) / $G_PREEMPT) } else { $y }
        if ($n.State -eq 'hold') { $y = $m.Hit; $top = [math]::Min($top, $m.Hit) }
        if ($n.State -eq 'gone' -or $top -gt 215) { foreach ($e in $n.Head, $n.Body, $n.Tail) { if ($e) { $Preview.Children.Remove($e) } }; $g.Notes.RemoveAt($i); continue }
        if ($n.State -eq 'miss') { foreach ($e in $n.Head, $n.Body, $n.Tail) { if ($e) { $e.Opacity = 0.4 } } }
        Move-ManiaNote $n $y $top
    }
    $holding = @{}; foreach ($n in $g.Notes) { if ($n.State -eq 'hold') { $holding[$n.C] = $true } }
    for ($c = 0; $c -lt $m.K; $c++) {
        if ($g.Auto -and -not $holding[$c] -and $now - $g.HitAt[$c] -gt 80) { $g.Held[$c] = $false }
        $on = $g.Held[$c]; $s = $g.Stage
        if ($s.Up[$c]) { $s.Up[$c].Visibility = if ($on) { 'Hidden' } else { 'Visible' } }
        if ($s.Down[$c]) { $s.Down[$c].Visibility = if ($on) { 'Visible' } else { 'Hidden' } }
        if ($s.Light[$c]) { $s.Light[$c].Opacity = if ($on) { 1 } else { [math]::Max(0.0, $s.Light[$c].Opacity - 0.12) } }
        if ($s.FlashN[$c]) { $s.FlashN[$c].Opacity = if ($holding[$c]) { 0 } else { [math]::Max(0.0, 1 - ($now - $g.HitAt[$c]) / 160) } }
        if ($s.FlashL[$c]) { $s.FlashL[$c].Opacity = if ($holding[$c]) { 1 } else { 0 } }
    }
    if ($g.Burst) {
        $age = $now - $g.BurstAt
        if ($age -gt 500) { $Preview.Children.Remove($g.Burst); $g.Burst = $null }
        else { Set-GScale $g.Burst $(if ($age -lt 80) { 0.8 + 0.2 * $age / 80 } else { 1 }); $g.Burst.Opacity = if ($age -gt 350) { 1 - ($age - 350) / 150 } else { 1 } }
    }
    if ($g.ComboShown -ne $g.Combo) {
        foreach ($e in $g.ComboEls) { $Preview.Children.Remove($e) }
        $g.ComboShown = $g.Combo; $g.ComboEls = @(if ($g.Combo) { Add-ManiaCombo $m $g.Combo })
    }
}

# the column under the mouse, or -1
function Get-ManiaMouseColumn { $x = [Windows.Input.Mouse]::GetPosition($Preview).X; $cols = $script:g.Mania.Cols; for ($i = 0; $i -lt $cols.Count; $i++) { if ($x -ge $cols[$i].X -and $x -lt $cols[$i].X + $cols[$i].W) { return $i } }; -1 }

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
        'Mania' { Show-PvMania $sk }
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
    Update-SkinList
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
    $script:over.Clear(); $script:maniaFrom = $null; Set-Base $script:baseDir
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

# one line in the skin list: the name and a delete button
function New-SkinItem($d) {
    $rb = [Windows.Controls.RadioButton]::new(); $rb.Style = $win.Resources['SkinItem']; $rb.GroupName = 'base'
    $t = [Windows.Controls.TextBlock]::new(); $t.Text = $d.Name; $t.TextTrimming = 'CharacterEllipsis'   # colour inherits from the item
    $bin = [Windows.Controls.Button]::new(); $bin.Style = $win.Resources['SkinBin']; $bin.Content = [string][char]0xE74D; $bin.Tag = $rb
    $bin.ToolTip = 'Delete this skin (moves it to the Recycle Bin)'; [Windows.Automation.AutomationProperties]::SetName($bin, "Delete $($d.Name)")
    $bin.Margin = [Windows.Thickness]::new(6, -2, -8, -2); $t.VerticalAlignment = 'Center'
    $bin.Add_Click({ param($s) Remove-Skin $s.Tag })
    $dp = [Windows.Controls.DockPanel]::new(); [Windows.Controls.DockPanel]::SetDock($bin, 'Right')
    [void]$dp.Children.Add($bin); [void]$dp.Children.Add($t)
    $rb.Content = $dp; $rb.ToolTip = $d.Name; $rb.Tag = $d.FullName
    $rb.Add_Checked({ param($s) Set-Base $s.Tag })
    $rb
}

function Set-SkinFilter {
    $q = $SkinSearch.Text.Trim()
    foreach ($rb in $SkinList.Children) { $rb.Visibility = if (-not $q -or $rb.ToolTip -like "*$q*") { 'Visible' } else { 'Collapsed' } }
}

# Windows stamps the folder whenever a skin is added, renamed or removed, so checking for news costs nothing
function Test-SkinsChanged { [IO.Directory]::Exists($script:skinsRoot) -and [IO.Directory]::GetLastWriteTimeUtc($script:skinsRoot) -ne $script:skinsSeen }

# matches the list to the Skins folder and keeps your work; -Reload also re-reads the skins that were already there
function Update-SkinList([switch]$Reload) {
    if (-not [IO.Directory]::Exists($script:skinsRoot)) { $Status.Text = "Can't find the Skins folder: $($script:skinsRoot)"; return }
    $first = $null -eq $script:skinsSeen
    $script:skinsSeen = [IO.Directory]::GetLastWriteTimeUtc($script:skinsRoot)   # before reading: a skin that arrives meanwhile is found next time
    $now = @(Get-ChildItem -LiteralPath $script:skinsRoot -Directory | Sort-Object Name)
    $gone = @($SkinList.Children | Where-Object { $now.FullName -notcontains $_.Tag })
    foreach ($rb in $gone) { $SkinList.Children.Remove($rb) }
    $added = @()
    for ($i = 0; $i -lt $now.Count; $i++) {
        if ($i -lt $SkinList.Children.Count -and $SkinList.Children[$i].Tag -eq $now[$i].FullName) { continue }
        $SkinList.Children.Insert($i, (New-SkinItem $now[$i])); $added += $now[$i].Name
    }
    $script:skinDirs = $now; $SkinCount.Text = "YOUR SKINS ($($now.Count))"; Set-SkinFilter
    if ($first -or -not ($added.Count -or $gone.Count -or $Reload)) { return }
    # parts taken from a skin that is gone have no files left to copy
    $lost = @($script:over.Keys | Where-Object { @($script:over[$_].Files | Where-Object { -not [IO.File]::Exists($_) }).Count })
    foreach ($k in $lost) { [void]$script:over.Remove($k) }
    foreach ($s in $script:insta, $script:ownAp) { if ($s) { foreach ($v in $s.Over.Values) { if ($v.Was -and @($v.Was.Files | Where-Object { -not [IO.File]::Exists($_) }).Count) { $v.Was = $null } } } }
    Stop-Game; $script:maniaInis = @{}; $script:mPics = @{}; foreach ($a in $script:gAssets, $script:mAssets) { if ($a) { $a.Sig = '' } }   # the previews load their pictures again
    $noBase = $script:baseDir -and $now.FullName -notcontains $script:baseDir
    if ($noBase) { $blank.IsChecked = $true } else { Update-All }
    $say = @(
        if ($added.Count -eq 1) { "New skin: $($added[0])." } elseif ($added.Count) { "$($added.Count) new skins." }
        if ($gone.Count) { "$($gone.Count) skin(s) no longer in the folder." }
        if ($noBase) { 'The skin you were editing is gone, so skin studio switched to Blank.' }
        if ($lost.Count) { "$($lost.Count) part(s) you took from a removed skin went back to the base skin." }
    )
    $Status.Text = if ($say.Count) { $say -join ' ' } else { "No new skins. You have $($now.Count)." }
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
    Save-Settings $d.SelectedPath (Test-AutoUpdate)
    $d.SelectedPath
}

# the skin list is built at startup, so switching folders restarts the app
function Switch-SkinsFolder {
    if ($script:over.Count -and [Windows.MessageBox]::Show('Switching the Skins folder restarts skin studio, and your unsaved changes will be lost. Continue?',
            'Skins folder', 'OKCancel', 'Warning') -ne 'OK') { return }
    $new = Select-SkinsFolder $script:skinsRoot
    if (-not $new -or $new -eq $script:skinsRoot) { return }
    Restart-App
}

function Restart-App {
    Start-Process powershell -WindowStyle Hidden -ArgumentList '-NoProfile', '-STA', '-ExecutionPolicy', 'Bypass', '-File', "`"$script:self`""
    $win.Close()
}

# ---------- updates (UI) ----------

# what the update box says, and its button: a label and what a click does
function Show-Update($text, $button, $do) {
    $UpdText.Text = $text; $script:updDo = $do
    $UpdGo.Content = $button; $UpdGo.Visibility = if ($button) { 'Visible' } else { 'Collapsed' }
}

# looks for an update in the background; -Install also installs it
function Start-Update([switch]$Install) {
    if ($script:upd) { return }
    Show-Update $(if ($Install) { 'Getting the newest version from GitHub...' } else { 'Checking GitHub...' })
    $sync = [hashtable]::Synchronized(@{ Swapping = $false })
    $code = ('Get-Web', 'Get-BlobSha', 'Set-LineEnds', 'Test-SameFile', 'Find-Update', 'Install-Update' | ForEach-Object { "function $_ {`n$((Get-Item "function:$_").Definition)`n}" }) -join "`n"
    $code = "param(`$dir, `$api, `$raw, `$install, `$sync)`n`$ErrorActionPreference = 'Stop'`n$code`n`$u = Find-Update `$dir `$api; `$u.Installed = `$false; if (`$install -and `$u.Files.Count) { Install-Update `$dir `$raw `$u `$sync; `$u.Installed = `$true }; `$u"
    $ps = [powershell]::Create(); [void]$ps.AddScript($code).AddArgument($PSScriptRoot).AddArgument($UPDATE_API).AddArgument($UPDATE_RAW).AddArgument([bool]$Install).AddArgument($sync)
    $script:upd = @{ PS = $ps; H = $ps.BeginInvoke(); Sync = $sync }
    $updTimer.Start()
}

function Watch-Update {
    $p = $script:upd; if (-not $p.H.IsCompleted) { return }
    $updTimer.Stop(); $script:upd = $null
    try { $u = @($p.PS.EndInvoke($p.H))[0]; if ($p.PS.HadErrors -and -not $u) { throw $p.PS.Streams.Error[0].Exception } }
    catch {
        $e = $_.Exception.GetBaseException(); $msg = $e.Message
        if ($e.Response -and [int]$e.Response.StatusCode -in 403, 429) { $msg = 'GitHub allows only so many checks an hour. Try again later.' } elseif ($e -is [Net.WebException]) { $msg = "Can't reach GitHub. $msg" }
        Show-Update $msg 'Try again' { Start-Update }; return
    } finally { $p.PS.Dispose() }
    $what = "$($u.Date): $($u.What)"
    if ($u.Installed) {
        Show-Update "Updated to the version of $what`n`nRestart skin studio to use it. The old version is in the backups folder." 'Restart now' { Invoke-UpdateRestart }
        $UpdLabel.Text = 'Restart to update'; $UpdBtn.Background = B '#FF66AB'; $Status.Text = 'Skin studio was updated. Restart it when you are ready: your work is not interrupted.'
        $script:updReady = $true
    } elseif (-not $u.Files.Count) { Show-Update "You have the newest version.`n$what" }
    elseif ($script:isGit) { Show-Update "GitHub has a different version ($what).`n`nThis folder is a Git copy, so skin studio won't overwrite your code. Use git pull instead." }
    else { Show-Update "A new version is available.`n$what" 'Install update' { Start-Update -Install } }
}

function Invoke-UpdateRestart {
    if (($script:over.Count -or $script:maniaFrom) -and [Windows.MessageBox]::Show($win, 'Restarting now loses the changes you have not saved as a skin. Continue?', 'Restart skin studio', 'OKCancel', 'Warning') -ne 'OK') { return }
    Restart-App
}

try {
    (Get-Process -Id $PID).PriorityClass = 'BelowNormal'
    $win = [Windows.Markup.XamlReader]::Parse($xaml)
    try { [void][Px]::SetCurrentProcessExplicitAppUserModelID('FirdausYudha.OsuSkinStudio') } catch {}   # must run before the window appears
    $iconFile = Join-Path $PSScriptRoot 'assets\icon.png'   # title bar and taskbar icon
    if ([IO.File]::Exists($iconFile)) { $win.Icon = [Windows.Media.Imaging.BitmapFrame]::Create([IO.MemoryStream]::new([IO.File]::ReadAllBytes($iconFile)), 'None', 'OnLoad') }
    foreach ($n in 'TabPanel', 'SkinList', 'ElementsPanel', 'CatPanel', 'ElemList', 'IniPanel', 'IniForm', 'DesignPanel', 'SelTitle', 'ImportBtn', 'ResetBtn', 'CandList',
        'Status', 'NewName', 'SaveNew', 'Overwrite', 'ExportOsk', 'CurPrev', 'CurFill', 'CurBorder', 'CurSize', 'CurGlow', 'TrailMatch', 'TrailNone', 'TrailKeep', 'CurGo', 'HcInstafade', 'HcOwnAp', 'HideHp', 'ModuleBtn', 'UpdBtn', 'UpdLabel', 'UpdPopup', 'UpdText', 'UpdGo', 'UpdAuto', 'BrowserBtn', 'SkinsDirBtn', 'SkinsRefresh', 'StopSnd', 'ZoomOut', 'ZoomReset', 'ZoomIn', 'PvBox', 'PvGrip', 'PaceSlider', 'PaceText', 'LeftCol', 'LeftGap', 'LeftSplit', 'LeftPanel', 'SideBtn', 'RightCol', 'RightSplit', 'ElemSearch', 'CandSearch',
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
    $script:skinDirs = @(); $script:skinsSeen = $null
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
    $starter.Add_Checked({ Use-StarterTemplate }); $blank.Add_Checked({ Set-Base $null })
    $SkinSearch.Add_TextChanged({ Set-SkinFilter })
    $SkinsRefresh.Add_Click({ Update-SkinList -Reload })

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
    $script:upd = $null; $script:updDo = $null; $script:updReady = $false; $script:isGit = Test-Path -LiteralPath (Join-Path $PSScriptRoot '.git')
    $updTimer = [Windows.Threading.DispatcherTimer]::new(); $updTimer.Interval = [TimeSpan]::FromMilliseconds(200); $updTimer.Add_Tick({ Watch-Update })
    $UpdAuto.IsChecked = (Test-AutoUpdate) -and -not $script:isGit; $UpdAuto.IsEnabled = -not $script:isGit
    $UpdAuto.Add_Click({ try { Set-AutoUpdate ([bool]$UpdAuto.IsChecked) } catch { $Status.Text = "Couldn't save that: $($_.Exception.Message)" } })
    $UpdGo.Add_Click({ & $script:updDo })
    $UpdBtn.Add_Click({ $UpdPopup.IsOpen = $true; if (-not $script:updReady) { Start-Update } })
    $win.Add_ContentRendered({ if ($UpdAuto.IsChecked) { Start-Update -Install } })   # in the background, after the window is up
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
    $win.Add_Activated({ Start-PreviewAnim; if (Test-SkinsChanged) { Update-SkinList } })   # back from osu! or Explorer: pick up new skins
    $win.Add_Deactivated({ Stop-Game; Stop-PreviewAnim })   # nothing runs while you're in osu!, so it costs nothing in the background
    $AiModels.Add_SelectionChanged({ if ($AiModels.SelectedItem) { $AiModel.Text = $AiModels.SelectedItem; $AiModels.Visibility = 'Collapsed' } })
    $win.Add_KeyDown({
            param($s, $e)
            if ($e.Key -eq 'S' -and [Windows.Input.Keyboard]::Modifiers -eq 'Control') { $e.Handled = $true; Save-NewSkin; return }
            if ($e.Key -eq 'Escape') { Stop-Sound; return }
            if ($e.Key -eq 'F5') { $e.Handled = $true; Update-SkinList -Reload; return }
            if ($e.Key -eq 'F' -and [Windows.Input.Keyboard]::Modifiers -eq 'Control') { $e.Handled = $true; [void]$ElemSearch.Focus(); $ElemSearch.SelectAll(); return }
            if ($e.Key -eq 'B' -and [Windows.Input.Keyboard]::Modifiers -eq 'Control') { $e.Handled = $true; Switch-Sidebar; return }
            # Z / X tap like in game, unless you're typing somewhere
            $typing = [Windows.Input.Keyboard]::FocusedElement -is [Windows.Controls.TextBox] -or [Windows.Input.Keyboard]::FocusedElement -is [Windows.Controls.PasswordBox]
            if ($script:g -and $script:g.Mania) {
                $c = [array]::IndexOf($script:g.Keys, "$($e.Key)")
                if ($c -ge 0) { $e.Handled = $true; if (-not $e.IsRepeat) { Press-Mania $c } }
                return
            }
            if (($e.Key -eq 'Z' -or $e.Key -eq 'X') -and -not $e.IsRepeat -and -not $typing) {
                $e.Handled = $true
                if ($script:g) { Press-Game "$($e.Key)" } else { Invoke-PreviewHit }
            }
        })
    $win.Add_KeyUp({ param($s, $e) if ($script:g -and $script:g.Mania) { $c = [array]::IndexOf($script:g.Keys, "$($e.Key)"); if ($c -ge 0) { $e.Handled = $true; Release-Mania $c } } elseif ($e.Key -eq 'Z' -or $e.Key -eq 'X') { Release-Game "$($e.Key)" } })
    $win.Add_SourceInitialized({ try { [Px]::DarkTitle([Windows.Interop.WindowInteropHelper]::new($win).Handle, 0x001C1417) } catch {} })
    $win.Add_Closed({ if ($script:upd) { $n = 0; while ($script:upd.Sync.Swapping -and $n++ -lt 100) { Start-Sleep -Milliseconds 50 } }; Stop-Game; Clear-ManiaFx; if ($script:gAssets) { foreach ($pool in $script:gAssets.Fx.Values) { foreach ($p in $pool) { $p.Dispose() } } }; $player.Dispose(); Remove-Item -LiteralPath $script:work -Recurse -Force -ErrorAction SilentlyContinue })

    Show-IniForm
    Update-SkinList
    $blank.IsChecked = $true   # triggers Set-Base with the template
    [void]$win.ShowDialog()
} catch {
    [Windows.MessageBox]::Show("$_`n`n$($_.ScriptStackTrace)", 'osu! skin studio') | Out-Null
}
