# Opens the app, picks a base skin and the Circles group (through UI Automation, no mouse), saves docs/screenshot.png, then closes it.
# Captures the window itself (PrintWindow), so other windows on top don't matter. Don't minimize it.
# Usage: powershell -ExecutionPolicy Bypass -File tools\screenshot.ps1 [-Skin 'WhiteCat 2.1 ~ new'] [-Wait 3]
param([string]$Skin = 'WhiteCat 2.1 ~ new', [int]$Wait = 3)

Add-Type -AssemblyName System.Drawing, UIAutomationClient, UIAutomationTypes
Add-Type @'
using System; using System.Runtime.InteropServices;
public static class Win {
    public struct RECT { public int L, T, R, B; }
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr hdc, uint flags);
    [DllImport("dwmapi.dll")] public static extern int DwmGetWindowAttribute(IntPtr h, int attr, out RECT r, int size);
}
'@
[void][Win]::SetProcessDPIAware()   # real pixel sizes on scaled displays
$UIA = [Windows.Automation.AutomationElement]

function Find-Named($root, $pattern) {
    $root.FindAll('Descendants', [Windows.Automation.Condition]::TrueCondition) | Where-Object { $_.Current.Name -like $pattern } | Select-Object -First 1
}
function Select-Item($el) { $el.GetCurrentPattern([Windows.Automation.SelectionItemPattern]::Pattern).Select() }

$root = Split-Path $PSScriptRoot
$app = Start-Process powershell -PassThru -WindowStyle Hidden -ArgumentList '-NoProfile', '-STA', '-ExecutionPolicy', 'Bypass', '-File', "`"$root\skin-studio.ps1`""
try {
    for ($i = 0; $i -lt 100 -and $app.MainWindowHandle -eq 0; $i++) { Start-Sleep -Milliseconds 200; $app.Refresh() }
    if ($app.MainWindowHandle -eq 0) { throw 'App window did not appear.' }
    Start-Sleep -Seconds 3
    $h = $app.MainWindowHandle
    $w = $UIA::FromHandle($h)

    $base = $w.FindAll('Descendants', [Windows.Automation.PropertyCondition]::new($UIA::ControlTypeProperty, [Windows.Automation.ControlType]::RadioButton)) |
        Where-Object { $_.Current.HelpText -like "*$Skin*" -or (Find-Named $_ "*$Skin*") } | Select-Object -First 1
    if ($base) { Select-Item $base } else { Write-Warning "Skin '$Skin' not found, keeping blank." }
    Start-Sleep -Seconds 2
    Select-Item (Find-Named $w 'Circles')
    Start-Sleep -Seconds $Wait

    $win = New-Object Win+RECT; [void][Win]::GetWindowRect($h, [ref]$win)
    $frame = New-Object Win+RECT; [void][Win]::DwmGetWindowAttribute($h, 9, [ref]$frame, 16)   # 9 = visible bounds, without the shadow
    $bmp = New-Object Drawing.Bitmap ($win.R - $win.L), ($win.B - $win.T)
    $g = [Drawing.Graphics]::FromImage($bmp)
    $hdc = $g.GetHdc(); [void][Win]::PrintWindow($h, $hdc, 2); $g.ReleaseHdc($hdc); $g.Dispose()   # 2 = render WPF content too
    $crop = $bmp.Clone([Drawing.Rectangle]::new($frame.L - $win.L, $frame.T - $win.T, $frame.R - $frame.L, $frame.B - $frame.T), $bmp.PixelFormat)
    $out = Join-Path $root 'docs\screenshot.png'
    New-Item -ItemType Directory -Force (Split-Path $out) | Out-Null
    $crop.Save($out, [Drawing.Imaging.ImageFormat]::Png)
    "Saved $out ($($crop.Width)x$($crop.Height))"
} finally {
    Stop-Process -Id $app.Id -ErrorAction SilentlyContinue
}
