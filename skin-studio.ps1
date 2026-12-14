# osu! skin studio: mix and match elements from your installed skins, import your own files,
# generate cursors / hit circles / numbers, edit skin.ini, then save as a new skin, overwrite one, or export .osk.
param([switch]$SelfTest)   # -SelfTest runs the logic checks without opening the window

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.IO.Compression.FileSystem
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
}
'@

$PLAY = [string][char]0x25B6

$CATALOG = [ordered]@{
    'Hitsounds'   = 'normal-hitnormal', 'normal-hitclap', 'normal-hitwhistle', 'normal-hitfinish',
                    'soft-hitnormal', 'soft-hitclap', 'soft-hitwhistle', 'soft-hitfinish',
                    'drum-hitnormal', 'drum-hitclap', 'drum-hitwhistle', 'drum-hitfinish',
                    'normal-slidertick', 'soft-slidertick', 'drum-slidertick', 'normal-sliderslide', 'soft-sliderslide',
                    'normal-sliderwhistle', 'spinnerspin', 'spinnerbonus'
    'Game sounds' = 'combobreak', 'failsound', 'sectionpass', 'sectionfail', 'applause', 'count1s', 'count2s', 'count3s', 'gos', 'readys'
    'Menu sounds' = 'menuhit', 'menuclick', 'menuback', 'click-short', 'click-short-confirm', 'click-close', 'check-on', 'check-off',
                    'select-expand', 'select-difficulty', 'shutter', 'welcome', 'seeya', 'heartbeat',
                    'key-press-1', 'key-press-2', 'key-press-3', 'key-press-4', 'key-delete', 'key-movement', 'key-confirm', 'pause-loop'
    'Circles'     = 'hitcircle', 'hitcircleoverlay', 'approachcircle', 'sliderstartcircle', 'sliderstartcircleoverlay',
                    'sliderb0', 'sliderfollowcircle', 'reversearrow', 'sliderscorepoint', 'followpoint', 'lighting'
    'Cursor'      = 'cursor', 'cursortrail', 'cursormiddle', 'cursor-smoke'
    'Judgements'  = 'hit0', 'hit50', 'hit100', 'hit100k', 'hit300', 'hit300k', 'hit300g'
    'Numbers'     = @(0..9 | ForEach-Object { "default-$_" }) + @(0..9 | ForEach-Object { "score-$_" }) +
                    'score-x', 'score-percent', 'score-comma', 'score-dot'
    'Interface'   = 'scorebar-bg', 'scorebar-colour', 'play-skip', 'play-unranked', 'play-warningarrow',
                    'spinner-circle', 'spinner-background', 'spinner-approachcircle', 'spinner-clear', 'spinner-spin',
                    'count1', 'count2', 'count3', 'go', 'ready', 'section-pass', 'section-fail',
                    'pause-overlay', 'fail-background', 'ranking-panel', 'menu-back', 'menu-background', 'welcome_text'
}
$soundKeys = [Collections.Generic.HashSet[string]]::new()
foreach ($c in 'Hitsounds', 'Game sounds', 'Menu sounds') { foreach ($k in $CATALOG[$c]) { [void]$soundKeys.Add($k) } }

$INI_FIELDS = @(
    @{ K = 'Name'; S = 'General' }, @{ K = 'Author'; S = 'General' },
    @{ K = 'CursorCentre'; S = 'General'; Hint = '1 = cursor image centred, 0 = top-left' },
    @{ K = 'CursorExpand'; S = 'General'; Hint = '1 = cursor grows while clicking' },
    @{ K = 'CursorRotate'; S = 'General'; Hint = '1 = cursor spins' },
    @{ K = 'Combo1'; S = 'Colours'; Color = $true }, @{ K = 'Combo2'; S = 'Colours'; Color = $true },
    @{ K = 'Combo3'; S = 'Colours'; Color = $true }, @{ K = 'Combo4'; S = 'Colours'; Color = $true },
    @{ K = 'SliderBorder'; S = 'Colours'; Color = $true },
    @{ K = 'SliderTrackOverride'; S = 'Colours'; Color = $true; Hint = 'empty = use combo colour' }
)
$TEMPLATE_INI = '[General]', 'Name: My Skin', 'Author: ', 'Version: 2.7', 'CursorCentre: 1', '',
                '[Colours]', 'Combo1: 255,102,170', 'Combo2: 102,204,255', 'Combo3: 179,255,102', 'Combo4: 255,217,102', ''

$script:over = @{}          # element key -> @{ Files = full paths; Label = where it came from }
$script:ini = [Collections.Generic.List[string]]::new()
$script:baseDir = $null; $script:selKey = $null; $script:cat = 'Hitsounds'; $script:view = 'cat'; $script:genN = 0; $script:loadingIni = $false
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
    if (Test-Sound $key) { @($found | Select-Object -First 1) } else { $found }
}

function Get-Current($key) {
    if ($script:over.ContainsKey($key)) { @($script:over[$key].Files) } else { @(Find-Element $script:baseDir $key) }
}

function Get-Ini($key) {
    foreach ($l in $script:ini) { if ($l -match "^\s*$([regex]::Escape($key))\s*:(.*)$") { return $Matches[1].Trim() } }
    ''
}

# set or remove (empty value) a key inside a section, creating the section if needed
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

if ($SelfTest) {
    function Assert($cond, $what) { if (-not $cond) { throw "FAIL: $what" } }
    $script:ini = [Collections.Generic.List[string]]::new([string[]]@('[General]', 'Name: A', '', '[Colours]', 'Combo1: 1,2,3', ''))
    Set-Ini 'General' 'Author' 'me'; Set-Ini 'Colours' 'Combo1' '9,9,9'; Set-Ini 'Colours' 'Combo2' '4,5,6'
    Set-Ini 'Fonts' 'HitCirclePrefix' 'default'; Set-Ini 'General' 'Name' ''; Set-Ini 'General' 'Nope' ''
    Assert ((Get-Ini 'Author') -eq 'me') 'add key'
    Assert ((Get-Ini 'Combo1') -eq '9,9,9') 'replace key'
    Assert ((Get-Ini 'Combo2') -eq '4,5,6') 'add key to second section'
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

    $script:baseDir = $base; $script:work = Join-Path $t 'work'
    $script:over['cursor'] = @{ Files = (Save-Pair (New-Canvas 64 64 { param($dc) }) 'cursor'); Label = 'test' }
    $script:over['hit300'] = @{ Files = (Save-Pair (New-Canvas 64 64 { param($dc) }) 'hit300'); Label = 'test' }
    Build-Skin $out
    Assert ((Get-Item -LiteralPath (Join-Path $out 'cursor@2x.png')).Length -gt 10) 'override replaces file'
    Assert ([IO.File]::Exists((Join-Path $out 'normal-hitclap.ogg'))) 'base files copied'
    Assert (-not [IO.File]::Exists((Join-Path $out 'hit300-0.png'))) 'animated frames removed'
    Assert ((Get-Content -LiteralPath (Join-Path $out 'skin.ini')) -contains 'Author: me') 'skin.ini written'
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
  Title="osu! skin studio" Width="1240" Height="800" MinWidth="1000" MinHeight="560" WindowStartupLocation="CenterScreen"
  Background="#16161D" Foreground="#E8E8F0" FontFamily="Segoe UI" FontSize="13" UseLayoutRounding="True">
 <Window.Resources>
  <Style TargetType="Button">
   <Setter Property="Background" Value="#FF66AA"/><Setter Property="Foreground" Value="White"/>
   <Setter Property="Padding" Value="14,7"/><Setter Property="Cursor" Value="Hand"/><Setter Property="FontWeight" Value="SemiBold"/>
   <Setter Property="Template"><Setter.Value>
    <ControlTemplate TargetType="Button">
     <Border x:Name="b" Background="{TemplateBinding Background}" CornerRadius="6" Padding="{TemplateBinding Padding}">
      <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
     </Border>
     <ControlTemplate.Triggers>
      <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Opacity" Value="0.85"/></Trigger>
      <Trigger Property="IsEnabled" Value="False"><Setter TargetName="b" Property="Opacity" Value="0.5"/></Trigger>
     </ControlTemplate.Triggers>
    </ControlTemplate>
   </Setter.Value></Setter>
  </Style>
  <Style TargetType="ToggleButton">
   <Setter Property="Foreground" Value="#C8C8D8"/><Setter Property="Cursor" Value="Hand"/><Setter Property="Margin" Value="0,0,6,6"/>
   <Setter Property="Template"><Setter.Value>
    <ControlTemplate TargetType="ToggleButton">
     <Border x:Name="b" Background="#24242E" CornerRadius="14" Padding="12,5"><ContentPresenter/></Border>
     <ControlTemplate.Triggers>
      <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#30303C"/></Trigger>
      <Trigger Property="IsChecked" Value="True"><Setter TargetName="b" Property="Background" Value="#FF66AA"/><Setter Property="Foreground" Value="White"/></Trigger>
     </ControlTemplate.Triggers>
    </ControlTemplate>
   </Setter.Value></Setter>
  </Style>
  <Style TargetType="RadioButton" BasedOn="{StaticResource {x:Type ToggleButton}}"/>
  <Style x:Key="SkinItem" TargetType="RadioButton">
   <Setter Property="Foreground" Value="#C8C8D8"/><Setter Property="Cursor" Value="Hand"/><Setter Property="Margin" Value="0,0,0,2"/>
   <Setter Property="Template"><Setter.Value>
    <ControlTemplate TargetType="RadioButton">
     <Border x:Name="b" Background="Transparent" CornerRadius="6" Padding="10,6"><ContentPresenter/></Border>
     <ControlTemplate.Triggers>
      <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#24242E"/></Trigger>
      <Trigger Property="IsChecked" Value="True"><Setter TargetName="b" Property="Background" Value="#FF66AA"/><Setter Property="Foreground" Value="White"/></Trigger>
     </ControlTemplate.Triggers>
    </ControlTemplate>
   </Setter.Value></Setter>
  </Style>
  <Style TargetType="TextBox">
   <Setter Property="Background" Value="#24242E"/><Setter Property="Foreground" Value="#E8E8F0"/><Setter Property="BorderBrush" Value="#34343F"/>
   <Setter Property="Padding" Value="8,5"/><Setter Property="CaretBrush" Value="White"/><Setter Property="VerticalContentAlignment" Value="Center"/>
  </Style>
  <Style TargetType="CheckBox"><Setter Property="Foreground" Value="#C8C8D8"/><Setter Property="Margin" Value="0,4,0,0"/></Style>
  <Style x:Key="Label" TargetType="TextBlock">
   <Setter Property="Foreground" Value="#6E6E85"/><Setter Property="FontSize" Value="11"/><Setter Property="FontWeight" Value="SemiBold"/><Setter Property="Margin" Value="2,0,0,6"/>
  </Style>
  <Style x:Key="Card" TargetType="Border">
   <Setter Property="Background" Value="#1F1F28"/><Setter Property="CornerRadius" Value="8"/><Setter Property="Padding" Value="14"/>
   <Setter Property="Margin" Value="0,0,12,12"/><Setter Property="Width" Value="290"/>
  </Style>
  <Style x:Key="Swatch" TargetType="Border">
   <Setter Property="Width" Value="34"/><Setter Property="Height" Value="22"/><Setter Property="CornerRadius" Value="4"/>
   <Setter Property="BorderBrush" Value="#55FFFFFF"/><Setter Property="BorderThickness" Value="1"/><Setter Property="Cursor" Value="Hand"/>
   <Setter Property="Margin" Value="0,0,14,0"/><Setter Property="ToolTip" Value="Click to pick a colour"/>
  </Style>
  <Style x:Key="FieldLabel" TargetType="TextBlock">
   <Setter Property="Width" Value="64"/><Setter Property="Foreground" Value="#9A9AB0"/><Setter Property="VerticalAlignment" Value="Center"/>
  </Style>
 </Window.Resources>
 <Grid Margin="16">
  <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="*"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
  <DockPanel>
   <TextBlock Text="osu! skin studio" FontSize="20" FontWeight="Bold" VerticalAlignment="Center" Margin="0,0,28,0"/>
   <StackPanel x:Name="TabPanel" Orientation="Horizontal" VerticalAlignment="Center">
    <RadioButton GroupName="tab" Tag="ElementsPanel" Content="Elements" IsChecked="True"/>
    <RadioButton GroupName="tab" Tag="IniPanel" Content="skin.ini"/>
    <RadioButton GroupName="tab" Tag="DesignPanel" Content="Designer"/>
   </StackPanel>
  </DockPanel>
  <Grid Grid.Row="1" Margin="0,14,0,0">
   <Grid.ColumnDefinitions>
    <ColumnDefinition Width="240"/><ColumnDefinition Width="16"/><ColumnDefinition/><ColumnDefinition Width="16"/><ColumnDefinition Width="320"/>
   </Grid.ColumnDefinitions>
   <DockPanel>
    <TextBlock DockPanel.Dock="Top" Text="BASE SKIN" Style="{StaticResource Label}"/>
    <ScrollViewer VerticalScrollBarVisibility="Auto"><StackPanel x:Name="SkinList"/></ScrollViewer>
   </DockPanel>
   <Grid Grid.Column="2">
    <DockPanel x:Name="ElementsPanel">
     <WrapPanel x:Name="CatPanel" DockPanel.Dock="Top" Margin="0,0,0,6"/>
     <ScrollViewer VerticalScrollBarVisibility="Auto"><StackPanel x:Name="ElemList"/></ScrollViewer>
    </DockPanel>
    <ScrollViewer x:Name="IniPanel" Visibility="Collapsed" VerticalScrollBarVisibility="Auto">
     <StackPanel x:Name="IniForm"/>
    </ScrollViewer>
    <ScrollViewer x:Name="DesignPanel" Visibility="Collapsed" VerticalScrollBarVisibility="Auto">
     <WrapPanel>
      <Border Style="{StaticResource Card}">
       <StackPanel>
        <TextBlock Text="Cursor" FontSize="15" FontWeight="SemiBold"/>
        <Image x:Name="CurPrev" Width="96" Height="96" Margin="0,10"/>
        <StackPanel Orientation="Horizontal" Margin="0,0,0,8">
         <TextBlock Text="Fill" Style="{StaticResource FieldLabel}"/><Border x:Name="CurFill" Style="{StaticResource Swatch}" Tag="#FF66AA"/>
         <TextBlock Text="Border" Style="{StaticResource FieldLabel}" Width="48"/><Border x:Name="CurBorder" Style="{StaticResource Swatch}" Tag="#FFFFFF"/>
        </StackPanel>
        <DockPanel><TextBlock Text="Size" Style="{StaticResource FieldLabel}"/><Slider x:Name="CurSize" Minimum="16" Maximum="40" Value="28"/></DockPanel>
        <CheckBox x:Name="CurGlow" Content="Glow" IsChecked="True"/>
        <CheckBox x:Name="CurTrail" Content="Also make a matching cursor trail" IsChecked="True"/>
        <Button x:Name="CurGo" Content="Generate &amp; use" Margin="0,12,0,0"/>
       </StackPanel>
      </Border>
      <Border Style="{StaticResource Card}">
       <StackPanel>
        <TextBlock Text="Hit circles" FontSize="15" FontWeight="SemiBold"/>
        <TextBlock Text="The circle is white so osu! tints it with your combo colours." Foreground="#8A8AA0" TextWrapping="Wrap" Margin="0,4,0,0"/>
        <Image x:Name="HcPrev" Width="96" Height="96" Margin="0,10"/>
        <StackPanel Orientation="Horizontal" Margin="0,0,0,8">
         <TextBlock Text="Ring" Style="{StaticResource FieldLabel}"/><Border x:Name="HcRing" Style="{StaticResource Swatch}" Tag="#FFFFFF"/>
         <TextBlock Text="Approach" Style="{StaticResource FieldLabel}" Width="62"/><Border x:Name="HcApproach" Style="{StaticResource Swatch}" Tag="#FFFFFF"/>
        </StackPanel>
        <DockPanel><TextBlock Text="Ring width" Style="{StaticResource FieldLabel}"/><Slider x:Name="HcWidth" Minimum="4" Maximum="30" Value="14"/></DockPanel>
        <Button x:Name="HcGo" Content="Generate &amp; use" Margin="0,12,0,0"/>
       </StackPanel>
      </Border>
      <Border Style="{StaticResource Card}">
       <StackPanel>
        <TextBlock Text="Numbers" FontSize="15" FontWeight="SemiBold"/>
        <Image x:Name="NumPrev" Height="56" Margin="0,10" HorizontalAlignment="Left"/>
        <DockPanel Margin="0,0,0,8"><TextBlock Text="Font" Style="{StaticResource FieldLabel}"/><TextBox x:Name="NumFont" Text="Segoe UI Black" ToolTip="Any font installed on your PC"/></DockPanel>
        <StackPanel Orientation="Horizontal" Margin="0,0,0,4">
         <TextBlock Text="Fill" Style="{StaticResource FieldLabel}"/><Border x:Name="NumFill" Style="{StaticResource Swatch}" Tag="#FFFFFF"/>
         <TextBlock Text="Outline" Style="{StaticResource FieldLabel}" Width="52"/><Border x:Name="NumOutline" Style="{StaticResource Swatch}" Tag="#202030"/>
        </StackPanel>
        <CheckBox x:Name="NumDefault" Content="Hit circle numbers (default-0..9)" IsChecked="True"/>
        <CheckBox x:Name="NumScore" Content="Score numbers (score-0..9, x, %, comma, dot)" IsChecked="True"/>
        <Button x:Name="NumGo" Content="Generate &amp; use" Margin="0,12,0,0"/>
       </StackPanel>
      </Border>
      <Border Style="{StaticResource Card}">
       <StackPanel>
        <TextBlock Text="Recolor an image" FontSize="15" FontWeight="SemiBold"/>
        <TextBlock x:Name="TintTarget" Text="Select an image element in Elements first." Foreground="#8A8AA0" TextWrapping="Wrap" Margin="0,4,0,0"/>
        <Image x:Name="TintPrev" Width="96" Height="96" Margin="0,10"/>
        <StackPanel Orientation="Horizontal" Margin="0,0,0,8">
         <TextBlock Text="Colour" Style="{StaticResource FieldLabel}"/><Border x:Name="TintColor" Style="{StaticResource Swatch}" Tag="#66CCFF"/>
        </StackPanel>
        <DockPanel><TextBlock Text="Strength" Style="{StaticResource FieldLabel}"/><Slider x:Name="TintStrength" Minimum="0.1" Maximum="1" Value="0.8"/></DockPanel>
        <Button x:Name="TintGo" Content="Recolor &amp; use" Margin="0,12,0,0"/>
       </StackPanel>
      </Border>
     </WrapPanel>
    </ScrollViewer>
   </Grid>
   <Border Grid.Column="4" Background="#1A1A22" CornerRadius="8" Padding="12">
    <DockPanel>
     <StackPanel DockPanel.Dock="Top">
      <TextBlock Text="PREVIEW" Style="{StaticResource Label}"/>
      <Border Background="#101016" CornerRadius="6" Height="160" Margin="0,0,0,14" ClipToBounds="True"
              ToolTip="Hit circle, number and approach circle in your Combo1 colour, plus cursor and trail">
       <Canvas x:Name="Preview" ClipToBounds="True"/>
      </Border>
      <TextBlock Text="PICK FROM YOUR SKINS" Style="{StaticResource Label}"/>
      <TextBlock x:Name="SelTitle" Text="Select an element" FontSize="15" FontWeight="SemiBold" TextTrimming="CharacterEllipsis"/>
      <StackPanel Orientation="Horizontal" Margin="0,8,0,10">
       <Button x:Name="ImportBtn" Content="Import file..." Background="#2E2E3A" Margin="0,0,6,0" IsEnabled="False"/>
       <Button x:Name="ResetBtn" Content="Reset to base" Background="#2E2E3A" IsEnabled="False"/>
      </StackPanel>
     </StackPanel>
     <ScrollViewer VerticalScrollBarVisibility="Auto"><StackPanel x:Name="CandList"/></ScrollViewer>
    </DockPanel>
   </Border>
  </Grid>
  <Grid Grid.Row="2" Margin="0,12,0,0">
   <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
   <TextBlock x:Name="Status" Foreground="#9A9AB0" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/>
   <StackPanel Grid.Column="1" Orientation="Horizontal">
    <TextBlock Text="New skin name" Foreground="#9A9AB0" VerticalAlignment="Center" Margin="0,0,8,0"/>
    <TextBox x:Name="NewName" Width="220" Margin="0,0,8,0"/>
    <Button x:Name="SaveNew" Content="Save as new skin" Margin="0,0,6,0"/>
    <Button x:Name="Overwrite" Content="Overwrite base..." Background="#2E2E3A" Margin="0,0,6,0" ToolTip="Changes the base skin itself. A backup zip is made first."/>
    <Button x:Name="ExportOsk" Content="Export .osk" Background="#2E2E3A"/>
   </StackPanel>
  </Grid>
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
    # copy to a plain path first: skin folder names often contain # which breaks file URIs
    $tmp = Join-Path (New-WorkDir) ('pv' + [IO.Path]::GetExtension($file))
    [IO.File]::Copy($file, $tmp)
    $player.Source = [Windows.Media.Core.MediaSource]::CreateFromUri([uri]$tmp)
    $player.Play()
}

function New-Preview($key, $file, [int]$size) {
    if (Test-Sound $key) {
        $b = [Windows.Controls.Button]::new()
        $b.Content = $PLAY; $b.Width = $size; $b.Height = $size; $b.Padding = 0; $b.Background = B '#2E2E3A'; $b.Tag = $file
        $b.IsEnabled = [bool]$file; $b.ToolTip = 'Play'
        $b.Add_Click({ param($s) Play-Sound $s.Tag })
        return $b
    }
    $box = [Windows.Controls.Border]::new()
    $box.Width = $size; $box.Height = $size; $box.CornerRadius = [Windows.CornerRadius]::new(4)
    $box.Background = B '#2A2A36'   # checker-ish dark so white images stay visible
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

function New-ElemRow($key, $note) {
    $files = @(Get-Current $key)
    $row = [Windows.Controls.Border]::new()
    $row.Background = B $(if ($key -eq $script:selKey) { '#33334A' } else { '#1F1F28' })
    $row.CornerRadius = [Windows.CornerRadius]::new(6); $row.Padding = [Windows.Thickness]::new(8)
    $row.Margin = [Windows.Thickness]::new(0, 0, 0, 6); $row.Cursor = 'Hand'; $row.Tag = $key

    $dock = [Windows.Controls.DockPanel]::new()
    $pv = New-Preview $key $files[0] 40
    $pv.Margin = [Windows.Thickness]::new(0, 0, 12, 0)
    [Windows.Controls.DockPanel]::SetDock($pv, 'Left'); [void]$dock.Children.Add($pv)

    $text = [Windows.Controls.StackPanel]::new(); $text.VerticalAlignment = 'Center'
    [void]$text.Children.Add((New-Text $key 14 '#E8E8F0' 'SemiBold'))
    $src = if ($note) { New-Text $note 11 '#FFB366' }
           elseif ($script:over.ContainsKey($key)) { New-Text $script:over[$key].Label 11 '#FF8CC6' }
           elseif ($files.Count) { New-Text 'from base skin' 11 '#8A8AA0' }
           else { New-Text 'not in skin (osu! uses its default)' 11 '#5E5E72' }
    [void]$text.Children.Add($src)
    [void]$dock.Children.Add($text)
    $row.Child = $dock
    $row.Add_MouseLeftButtonUp({ param($s) Select-Element $s.Tag })
    $row
}

function Show-Category {
    $ElemList.Children.Clear()
    foreach ($k in $CATALOG[$script:cat]) { [void]$ElemList.Children.Add((New-ElemRow $k)) }
}

function Show-Candidates {
    $CandList.Children.Clear()
    $k = $script:selKey
    $SelTitle.Text = $k
    $ImportBtn.IsEnabled = $true
    $ResetBtn.IsEnabled = $script:over.ContainsKey($k)
    $any = $false
    foreach ($d in $script:skinDirs) {
        $files = @(Find-Element $d.FullName $k)
        if (-not $files.Count) { continue }
        $any = $true
        $row = [Windows.Controls.DockPanel]::new(); $row.Margin = [Windows.Thickness]::new(0, 0, 0, 6)
        $pv = New-Preview $k $files[0] 36; $pv.Margin = [Windows.Thickness]::new(0, 0, 10, 0)
        [Windows.Controls.DockPanel]::SetDock($pv, 'Left'); [void]$row.Children.Add($pv)
        $use = [Windows.Controls.Button]::new(); $use.Content = 'Use'; $use.Padding = [Windows.Thickness]::new(12, 4, 12, 4)
        $use.Tag = @{ Files = $files; Label = "from $($d.Name)"; Dir = $d.FullName }
        $use.Add_Click({ param($s) if ($s.Tag.Dir -eq $script:baseDir) { Reset-Selected } else { Set-Override $script:selKey $s.Tag.Files $s.Tag.Label } })
        [Windows.Controls.DockPanel]::SetDock($use, 'Right'); [void]$row.Children.Add($use)
        $all = [Windows.Controls.Button]::new(); $all.Content = 'All'; $all.Background = B '#2E2E3A'
        $all.Padding = [Windows.Thickness]::new(10, 4, 10, 4); $all.Margin = [Windows.Thickness]::new(0, 0, 6, 0)
        $all.Tag = $d; $all.ToolTip = "Use every $($script:cat) element this skin has"
        $all.Add_Click({ param($s) Use-Group $s.Tag })
        [Windows.Controls.DockPanel]::SetDock($all, 'Right'); [void]$row.Children.Add($all)
        $name = New-Text $d.Name 12 $(if ($d.FullName -eq $script:baseDir) { '#FF8CC6' } else { '#C8C8D8' })
        $name.VerticalAlignment = 'Center'; $name.ToolTip = $d.Name
        [void]$row.Children.Add($name)
        [void]$CandList.Children.Add($row)
    }
    if (-not $any) { [void]$CandList.Children.Add((New-Text 'None of your skins has this one. Import a file instead.' 12 '#8A8AA0')) }
    $isImage = -not (Test-Sound $k)
    $TintTarget.Text = if ($isImage) { "Recolors: $k" } else { 'Select an image element in Elements first.' }
}

function Select-Element($key) { $script:selKey = $key; Show-List; Show-Candidates }

function Show-List { if ($script:view -eq 'missing') { Show-Missing } else { Show-Category } }

# every group's missing elements plus images that only have a standard-size version; rows are clickable to fix them
function Show-Missing {
    $ElemList.Children.Clear()
    $total = 0; $lowres = 0
    foreach ($g in $CATALOG.Keys) {
        $missing = @($CATALOG[$g] | Where-Object { -not @(Get-Current $_).Count })
        $sdOnly = @(if ($g -notin 'Hitsounds', 'Game sounds', 'Menu sounds') {
                $CATALOG[$g] | Where-Object { $f = @(Get-Current $_); $f.Count -and -not ($f -like '*@2x.png') }
            })
        if (-not ($missing.Count + $sdOnly.Count)) { continue }
        $total += $missing.Count; $lowres += $sdOnly.Count
        $h = New-Text ("{0}: {1} missing, {2} without @2x" -f $g, $missing.Count, $sdOnly.Count) 13 '#C8C8D8' 'SemiBold'
        $h.Margin = [Windows.Thickness]::new(2, 10, 0, 6)
        [void]$ElemList.Children.Add($h)
        foreach ($k in $missing) { [void]$ElemList.Children.Add((New-ElemRow $k)) }
        foreach ($k in $sdOnly) { [void]$ElemList.Children.Add((New-ElemRow $k 'no @2x version: looks blurry on high resolution')) }
    }
    if (-not ($total + $lowres)) { [void]$ElemList.Children.Add((New-Text 'Nothing missing: every element has a file, and every image has @2x.' 13 '#B3FF66')) }
    else { $Status.Text = "$total element(s) missing (osu! fills them from its default skin), $lowres image(s) without @2x. Click one to fix it." }
}

function Update-All { Update-Count; Show-List; if ($script:selKey) { Show-Candidates }; Update-Preview }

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
    $Status.Text = 'Starter template ready: cursor, hit circles and numbers generated. Change colours in Designer and skin.ini, or swap parts from your skins.'
}

function Reset-Selected {
    [void]$script:over.Remove($script:selKey)
    Update-All
}

function Import-ForSelected {
    $k = $script:selKey
    $dlg = [Microsoft.Win32.OpenFileDialog]::new()
    $dlg.Filter = if (Test-Sound $k) { 'Sounds (wav, ogg, mp3)|*.wav;*.ogg;*.mp3' } else { 'Images|*.png;*.jpg;*.jpeg' }
    if ($dlg.ShowDialog() -ne $true) { return }
    $leaf = [IO.Path]::GetFileName($dlg.FileName)
    if (Test-Sound $k) {
        $dest = Join-Path (New-WorkDir) ($k + [IO.Path]::GetExtension($dlg.FileName).ToLower())
        [IO.File]::Copy($dlg.FileName, $dest)
        Set-Override $k @($dest) "imported $leaf"
    } else {
        Set-Override $k (Save-Pair (Read-Bitmap $dlg.FileName) $k) "imported $leaf (as @2x)"
    }
}

function Show-IniForm {
    $script:iniBoxes = @{}
    $IniForm.Children.Clear()
    [void]$IniForm.Children.Add((New-Text 'Only these common settings are shown. Every other line in skin.ini is kept as it is.' 12 '#8A8AA0'))
    foreach ($f in $INI_FIELDS) {
        $row = [Windows.Controls.StackPanel]::new(); $row.Orientation = 'Horizontal'; $row.Margin = [Windows.Thickness]::new(0, 10, 0, 0)
        $lbl = New-Text $f.K 13 '#C8C8D8'; $lbl.Width = 170; $lbl.VerticalAlignment = 'Center'
        $box = [Windows.Controls.TextBox]::new(); $box.Width = 240; $box.Tag = $f
        [void]$row.Children.Add($lbl); [void]$row.Children.Add($box)
        if ($f.Color) {
            $sw = [Windows.Controls.Border]::new(); $sw.Style = $win.Resources['Swatch']; $sw.Margin = [Windows.Thickness]::new(10, 0, 0, 0)
            $sw.Tag = '#000000'; $f.Swatch = $sw; $sw.DataContext = $box
            $sw.Add_MouseLeftButtonUp({ param($s) if (Select-Color $s) { $c = Get-Col $s; $s.DataContext.Text = "$($c.R),$($c.G),$($c.B)" } })
            [void]$row.Children.Add($sw)
        }
        if ($f.Hint) { $h = New-Text $f.Hint 11 '#6E6E85'; $h.VerticalAlignment = 'Center'; $h.Margin = [Windows.Thickness]::new(12, 0, 0, 0); [void]$row.Children.Add($h) }
        $box.Add_TextChanged({
                param($s)
                $fd = $s.Tag
                if ($fd.Swatch) {
                    $p = $s.Text -split '\s*,\s*'
                    if ($p.Count -ge 3 -and ($p[0..2] -match '^\d{1,3}$').Count -eq 3) { Set-Swatch $fd.Swatch ('#{0:X2}{1:X2}{2:X2}' -f [int]$p[0], [int]$p[1], [int]$p[2]) }
                }
                if (-not $script:loadingIni) { Set-Ini $fd.S $fd.K $s.Text.Trim(); if ($fd.K -eq 'Combo1') { Update-Preview } }
            })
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
    if ($CurTrail.IsChecked) {
        $t = New-Canvas 128 128 { param($dc) $dc.DrawEllipse((New-Brush (New-Argb 170 $fill)), $null, $c, $r * 0.55, $r * 0.55) }
        Set-Override 'cursortrail' (Save-Pair $t 'cursortrail') 'generated in Designer' -Quiet
    }
    Set-Ini 'General' 'CursorCentre' '1'; Update-IniForm; Update-All
}

function Get-Combo1 {
    $p = (Get-Ini 'Combo1') -split '\s*,\s*'
    try { [Windows.Media.Color]::FromRgb([byte]$p[0], [byte]$p[1], [byte]$p[2]) }
    catch { [Windows.Media.Color]::FromRgb(255, 102, 170) }   # missing or malformed in skin.ini
}

function Invoke-CircleGen {
    $w = $HcWidth.Value; $ring = Get-Col $HcRing; $ap = Get-Col $HcApproach; $c = [Windows.Point]::new(128, 128)
    $white = [Windows.Media.RadialGradientBrush]::new([Windows.Media.Colors]::White, [Windows.Media.Color]::FromRgb(208, 208, 214))
    $circle = New-Canvas 256 256 { param($dc) $dc.DrawEllipse($white, $null, $c, 118, 118) }
    $overlay = New-Canvas 256 256 { param($dc) $dc.DrawEllipse($null, [Windows.Media.Pen]::new((New-Brush $ring), $w), $c, 118 - $w / 2, 118 - $w / 2) }
    $approach = New-Canvas 256 256 { param($dc) $dc.DrawEllipse($null, [Windows.Media.Pen]::new((New-Brush $ap), 7), $c, 124, 124) }
    $combo = Get-Combo1
    $HcPrev.Source = New-Canvas 256 256 {
        param($dc)
        $dc.DrawEllipse([Windows.Media.RadialGradientBrush]::new((New-Argb 255 $combo), [Windows.Media.Color]::FromRgb([byte]($combo.R * 0.8), [byte]($combo.G * 0.8), [byte]($combo.B * 0.8))), $null, $c, 118, 118)
        $dc.DrawEllipse($null, [Windows.Media.Pen]::new((New-Brush $ring), $w), $c, 118 - $w / 2, 118 - $w / 2)
    }
    Set-Override 'hitcircle' (Save-Pair $circle 'hitcircle') 'generated in Designer' -Quiet
    Set-Override 'hitcircleoverlay' (Save-Pair $overlay 'hitcircleoverlay') 'generated in Designer' -Quiet
    Set-Override 'approachcircle' (Save-Pair $approach 'approachcircle') 'generated in Designer' -Quiet
    Update-All
}

function Invoke-NumberGen {
    $font = $NumFont.Text.Trim(); if (-not $font) { $font = 'Segoe UI' }
    $fill = Get-Col $NumFill; $edge = Get-Col $NumOutline
    if ($NumDefault.IsChecked) { foreach ($i in 0..9) { Set-Override "default-$i" (Save-Pair (New-Glyph "$i" $font 64 $fill $edge) "default-$i") "generated ($font)" -Quiet } }
    if ($NumScore.IsChecked) {
        $chars = [ordered]@{ 'score-x' = 'x'; 'score-percent' = '%'; 'score-comma' = ','; 'score-dot' = '.' }
        foreach ($i in 0..9) { $chars["score-$i"] = "$i" }
        foreach ($k in $chars.Keys) { Set-Override $k (Save-Pair (New-Glyph $chars[$k] $font 56 $fill $edge) $k) "generated ($font)" -Quiet }
    }
    $NumPrev.Source = New-Glyph '0123' $font 64 $fill $edge
    Update-All
}

function Get-Tinted($bmp, $color, [double]$strength = 1) {
    $src = [Windows.Media.Imaging.FormatConvertedBitmap]::new($bmp, [Windows.Media.PixelFormats]::Bgra32, $null, 0)
    $stride = $src.PixelWidth * 4
    $px = [byte[]]::new($stride * $src.PixelHeight); $src.CopyPixels($px, $stride, 0)
    [Px]::Tint($px, $color.R, $color.G, $color.B, $strength)
    [Windows.Media.Imaging.BitmapSource]::Create($src.PixelWidth, $src.PixelHeight, 96, 96, [Windows.Media.PixelFormats]::Bgra32, $null, $px, $stride)
}

# current image for a key, with the factor that converts its pixels to standard-size pixels (@2x = 0.5)
function Get-SkinImage($key) {
    $f = @(Get-Current $key) | Select-Object -First 1
    if (-not $f) { return $null }
    @{ Bmp = (Read-Bitmap $f); Scale = $(if ($f -like '*@2x.png') { 0.5 } else { 1 }) }
}

function Add-PreviewImage($img, $x, $y, $k) {
    $e = [Windows.Controls.Image]::new(); $e.Source = $img.Bmp
    $e.Width = $img.Bmp.PixelWidth * $img.Scale * $k; $e.Height = $img.Bmp.PixelHeight * $img.Scale * $k
    [Windows.Controls.Canvas]::SetLeft($e, $x - $e.Width / 2); [Windows.Controls.Canvas]::SetTop($e, $y - $e.Height / 2)
    [void]$Preview.Children.Add($e); $e
}

# redraws the preview from the current elements; the approach circle animates only while the window is active
function Update-Preview {
    $Preview.Children.Clear(); $script:apScale = $null
    $k = 0.75; $cx = 95; $cy = 80                # 0.75: a standard 128px hit circle shows at 96px
    $combo = Get-Combo1
    $hc = Get-SkinImage 'hitcircle'
    if ($hc) { $hc.Bmp = Get-Tinted $hc.Bmp $combo; [void](Add-PreviewImage $hc $cx $cy $k) }
    else {
        $el = [Windows.Shapes.Ellipse]::new(); $el.Width = 92; $el.Height = 92; $el.Fill = New-Brush $combo
        $el.Stroke = [Windows.Media.Brushes]::White; $el.StrokeThickness = 6
        [Windows.Controls.Canvas]::SetLeft($el, $cx - 46); [Windows.Controls.Canvas]::SetTop($el, $cy - 46); [void]$Preview.Children.Add($el)
    }
    foreach ($key in 'hitcircleoverlay', 'default-1') { $i = Get-SkinImage $key; if ($i) { [void](Add-PreviewImage $i $cx $cy $k) } }
    $ap = Get-SkinImage 'approachcircle'
    if ($ap) {
        $ap.Bmp = Get-Tinted $ap.Bmp $combo
        $e = Add-PreviewImage $ap $cx $cy $k
        $e.RenderTransformOrigin = [Windows.Point]::new(0.5, 0.5)
        $script:apScale = [Windows.Media.ScaleTransform]::new(1.8, 1.8); $e.RenderTransform = $script:apScale
        if ($win.IsActive) { Start-PreviewAnim }
    }
    $t = Get-SkinImage 'cursortrail'
    if ($t) { foreach ($j in 4..1) { $e = Add-PreviewImage $t (225 - $j * 11) (112 - $j * 6) $k; $e.Opacity = 1 - $j * 0.2 } }
    $c = Get-SkinImage 'cursor'
    if ($c) { [void](Add-PreviewImage $c 225 112 $k) }
    else { $Preview.Children.Add((New-Text 'cursor: osu! default' 10 '#5E5E72')) | Out-Null }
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
    $k = $script:selKey
    if (-not $k -or (Test-Sound $k)) { $Status.Text = 'Select an image element in the Elements tab first.'; return }
    $f = @(Get-Current $k)[0]
    if (-not $f) { $Status.Text = "$k isn't in this skin, so there is nothing to recolor. Pick or import it first."; return }
    $out = Get-Tinted (Read-Bitmap $f) (Get-Col $TintColor) $TintStrength.Value
    $TintPrev.Source = $out
    $files = if ($f -like '*@2x.png') { Save-Pair $out $k } else { $p = Join-Path (New-WorkDir) "$k.png"; Save-Png $out $p; @($p) }
    Set-Override $k $files 'recolored in Designer'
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

function Find-SkinsRoot {
    $saved = if (Test-Path -LiteralPath $settingsFile) { Get-Content -LiteralPath $settingsFile -TotalCount 1 }
    foreach ($p in $saved, (Join-Path (Split-Path $PSScriptRoot) 'Skins'), (Join-Path $env:LOCALAPPDATA 'osu!\Skins')) {
        if ($p -and (Test-Path -LiteralPath $p -PathType Container)) { return $p }
    }
    Add-Type -AssemblyName System.Windows.Forms
    $d = [Windows.Forms.FolderBrowserDialog]::new(); $d.Description = 'Choose your osu! Skins folder'
    if ($d.ShowDialog() -ne 'OK') { return $null }
    Set-Content -LiteralPath $settingsFile -Value $d.SelectedPath -Encoding UTF8
    $d.SelectedPath
}

try {
    (Get-Process -Id $PID).PriorityClass = 'BelowNormal'
    $win = [Windows.Markup.XamlReader]::Parse($xaml)
    foreach ($n in 'TabPanel', 'SkinList', 'ElementsPanel', 'CatPanel', 'ElemList', 'IniPanel', 'IniForm', 'DesignPanel', 'SelTitle', 'ImportBtn', 'ResetBtn', 'CandList',
        'Status', 'NewName', 'SaveNew', 'Overwrite', 'ExportOsk', 'CurPrev', 'CurFill', 'CurBorder', 'CurSize', 'CurGlow', 'CurTrail', 'CurGo',
        'HcPrev', 'HcRing', 'HcApproach', 'HcWidth', 'HcGo', 'NumPrev', 'NumFont', 'NumFill', 'NumOutline', 'NumDefault', 'NumScore', 'NumGo',
        'TintTarget', 'TintPrev', 'TintColor', 'TintStrength', 'TintGo', 'Preview') {
        Set-Variable -Name $n -Value $win.FindName($n)
    }
    $win.Dispatcher.Add_UnhandledException({ param($s, $e) $Status.Text = "Error: $($e.Exception.Message)"; $e.Handled = $true })

    $null = [Windows.Media.Playback.MediaPlayer, Windows.Media.Playback, ContentType = WindowsRuntime]
    $null = [Windows.Media.Core.MediaSource, Windows.Media.Core, ContentType = WindowsRuntime]
    $player = [Windows.Media.Playback.MediaPlayer]::new(); $player.Volume = 0.5

    $script:skinsRoot = Find-SkinsRoot
    if (-not $script:skinsRoot) { return }
    $script:skinDirs = @(Get-ChildItem -LiteralPath $script:skinsRoot -Directory | Sort-Object Name)

    foreach ($rb in $TabPanel.Children) {
        $rb.Add_Checked({
                param($s)
                foreach ($p in $ElementsPanel, $IniPanel, $DesignPanel) { $p.Visibility = if ($p.Name -eq $s.Tag) { 'Visible' } else { 'Collapsed' } }
            })
    }
    foreach ($c in $CATALOG.Keys) {
        $rb = [Windows.Controls.RadioButton]::new(); $rb.GroupName = 'cat'; $rb.Content = $c; $rb.Tag = $c
        $rb.IsChecked = $c -eq $script:cat
        $rb.Add_Checked({ param($s) $script:cat = $s.Tag; $script:view = 'cat'; Show-List })
        [void]$CatPanel.Children.Add($rb)
    }
    $miss = [Windows.Controls.RadioButton]::new(); $miss.GroupName = 'cat'; $miss.Margin = [Windows.Thickness]::new(12, 0, 6, 6)
    $miss.Content = 'Missing parts'; $miss.ToolTip = 'Elements this skin lacks, and images without an HD (@2x) version'
    $miss.Add_Checked({ $script:view = 'missing'; Show-List })
    [void]$CatPanel.Children.Add($miss)
    $blank = [Windows.Controls.RadioButton]::new(); $blank.Style = $win.Resources['SkinItem']; $blank.GroupName = 'base'
    $blank.Content = '(blank: start from osu! default)'; $blank.Tag = ''
    $starter = [Windows.Controls.RadioButton]::new(); $starter.Style = $win.Resources['SkinItem']; $starter.GroupName = 'base'
    $starter.Content = '(starter template: generated basics)'; $starter.Tag = 'starter'
    $starter.ToolTip = 'Blank skin with a generated cursor, hit circles and numbers to build on'
    [void]$SkinList.Children.Add($starter)
    [void]$SkinList.Children.Add($blank)
    foreach ($d in $script:skinDirs) {
        $rb = [Windows.Controls.RadioButton]::new(); $rb.Style = $win.Resources['SkinItem']; $rb.GroupName = 'base'
        $t = [Windows.Controls.TextBlock]::new(); $t.Text = $d.Name; $t.TextTrimming = 'CharacterEllipsis'   # colour inherits from the item
        $rb.Content = $t; $rb.ToolTip = $d.Name; $rb.Tag = $d.FullName
        [void]$SkinList.Children.Add($rb)
    }
    foreach ($rb in $SkinList.Children) {
        $rb.Add_Checked({ param($s) if ($s.Tag -eq 'starter') { Use-StarterTemplate } else { Set-Base $(if ($s.Tag) { $s.Tag } else { $null }) } })
    }

    foreach ($s in $CurFill, $CurBorder, $HcRing, $HcApproach, $NumFill, $NumOutline, $TintColor) {
        Set-Swatch $s $s.Tag
        $s.Add_MouseLeftButtonUp({ param($x) [void](Select-Color $x) })
    }
    $CurGo.Add_Click({ Invoke-CursorGen })
    $HcGo.Add_Click({ Invoke-CircleGen })
    $NumGo.Add_Click({ Invoke-NumberGen })
    $TintGo.Add_Click({ Invoke-Tint })
    $ImportBtn.Add_Click({ Import-ForSelected })
    $ResetBtn.Add_Click({ Reset-Selected })
    $SaveNew.Add_Click({ Save-NewSkin })
    $Overwrite.Add_Click({ Save-OverBase })
    $ExportOsk.Add_Click({ Export-Osk })
    $win.Add_Activated({ Start-PreviewAnim })
    $win.Add_Deactivated({ Stop-PreviewAnim })   # no animation while you're in osu!, so it costs nothing in the background
    $win.Add_Closed({ $player.Dispose(); Remove-Item -LiteralPath $script:work -Recurse -Force -ErrorAction SilentlyContinue })

    Show-IniForm
    $blank.IsChecked = $true   # triggers Set-Base with the template
    [void]$win.ShowDialog()
} catch {
    [Windows.MessageBox]::Show("$_`n`n$($_.ScriptStackTrace)", 'osu! skin studio') | Out-Null
}
