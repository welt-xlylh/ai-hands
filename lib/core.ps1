# hands/lib/core.ps1 — 底层手脚：截图、鼠标、键盘、找窗口、窗口矩形、提权探测
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Add-Type @"
using System;
using System.Runtime.InteropServices;
public class HandsNative {
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
    [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint dx, uint dy, int d, UIntPtr e);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int n);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hWnd, out RECT lpRect);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint pid);
    [DllImport("kernel32.dll")] public static extern IntPtr OpenProcess(uint access, bool inherit, uint pid);
    [DllImport("kernel32.dll")] public static extern bool CloseHandle(IntPtr h);
    [DllImport("advapi32.dll")] public static extern bool OpenProcessToken(IntPtr h, uint access, out IntPtr token);
    [DllImport("advapi32.dll")] public static extern bool GetTokenInformation(IntPtr token, int infoClass, out uint info, int len, out int retLen);
}
"@
[void][HandsNative]::SetProcessDPIAware()

function H-Click([int]$x, [int]$y, [int]$times = 1) {
    [void][HandsNative]::SetCursorPos($x, $y)
    Start-Sleep -Milliseconds 60
    for ($i = 0; $i -lt $times; $i++) {
        [HandsNative]::mouse_event(0x0002, 0, 0, 0, [UIntPtr]::Zero)
        Start-Sleep -Milliseconds 30
        [HandsNative]::mouse_event(0x0004, 0, 0, 0, [UIntPtr]::Zero)
        Start-Sleep -Milliseconds 60
    }
}

function H-Move([int]$x, [int]$y) {
    [void][HandsNative]::SetCursorPos($x, $y)
}

# 滚轮：amount 正数向上，负数向下；horizontal 为真则横向
function H-Scroll([int]$x, [int]$y, [int]$amount, [bool]$horizontal = $false) {
    if ($amount -eq 0) { return }
    [void][HandsNative]::SetCursorPos($x, $y)
    Start-Sleep -Milliseconds 60
    $flag = 0x0800
    if ($horizontal) { $flag = 0x1000 }   # MOUSEEVENTF_HWHEEL
    $step = 120
    if ($amount -lt 0) { $step = -120 }
    $n = [Math]::Abs($amount)
    for ($i = 0; $i -lt $n; $i++) {
        [HandsNative]::mouse_event([uint32]$flag, 0, 0, $step, [UIntPtr]::Zero)
        Start-Sleep -Milliseconds 25
    }
}

# 拖拽：从 (x1,y1) 按下，分 steps 步移动到 (x2,y2)，松开
function H-Drag([int]$x1, [int]$y1, [int]$x2, [int]$y2, [int]$steps = 12) {
    if ($steps -lt 1) { $steps = 1 }
    [void][HandsNative]::SetCursorPos($x1, $y1)
    Start-Sleep -Milliseconds 80
    [HandsNative]::mouse_event(0x0002, 0, 0, 0, [UIntPtr]::Zero)   # left down
    Start-Sleep -Milliseconds 60
    for ($i = 1; $i -le $steps; $i++) {
        $x = [int]($x1 + ($x2 - $x1) * $i / $steps)
        $y = [int]($y1 + ($y2 - $y1) * $i / $steps)
        [void][HandsNative]::SetCursorPos($x, $y)
        Start-Sleep -Milliseconds 15
    }
    Start-Sleep -Milliseconds 60
    [HandsNative]::mouse_event(0x0004, 0, 0, 0, [UIntPtr]::Zero)   # left up
}

function H-Paste([string]$text) {
    Set-Clipboard -Value $text
    Start-Sleep -Milliseconds 80
    [System.Windows.Forms.SendKeys]::SendWait('^v')
}

function H-Key([string]$key) {
    [System.Windows.Forms.SendKeys]::SendWait($key)
}

function H-Shot([string]$path = "") {
    $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
    $bmp = New-Object System.Drawing.Bitmap $b.Width, $b.Height
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.CopyFromScreen($b.X, $b.Y, 0, 0, $bmp.Size)
    $g.Dispose()
    if (-not $path) {
        $path = Join-Path $env:TEMP ("hands-shot-" + (Get-Date -Format 'yyyyMMdd-HHmmss') + ".png")
    }
    $bmp.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
    $bmp.Dispose()
    return $path
}

function H-ShotRegion([int]$x, [int]$y, [int]$w, [int]$h, [string]$path = "") {
    $bmp = New-Object System.Drawing.Bitmap $w, $h
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.CopyFromScreen($x, $y, 0, 0, (New-Object System.Drawing.Size $w, $h))
    $g.Dispose()
    if (-not $path) {
        $path = Join-Path $env:TEMP ("hands-region-" + (Get-Date -Format 'yyyyMMdd-HHmmss') + ".png")
    }
    $bmp.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
    $bmp.Dispose()
    return $path
}

function H-Windows {
    Add-Type -AssemblyName UIAutomationClient
    Add-Type -AssemblyName UIAutomationTypes
    $AE = [System.Windows.Automation.AutomationElement]
    $root = $AE::RootElement
    $wins = $root.FindAll([System.Windows.Automation.TreeScope]::Children, [System.Windows.Automation.Condition]::TrueCondition)
    $out = @()
    foreach ($w in $wins) {
        try {
            $n = $w.Current.Name
            if ($n) { $out += [pscustomobject]@{ title = $n; hwnd = $w.Current.NativeWindowHandle } }
        } catch {}
    }
    return $out
}

function H-MatchWindowItems([string]$title) {
    Add-Type -AssemblyName UIAutomationClient
    Add-Type -AssemblyName UIAutomationTypes
    $AE = [System.Windows.Automation.AutomationElement]
    $root = $AE::RootElement
    $wins = $root.FindAll([System.Windows.Automation.TreeScope]::Children, [System.Windows.Automation.Condition]::TrueCondition)
    $out = @()
    foreach ($w in $wins) {
        try {
            $n = $w.Current.Name
            if ($n -like "*$title*") { $out += [pscustomobject]@{ title = $n; hwnd = $w.Current.NativeWindowHandle } }
        } catch {}
    }
    return $out
}

function H-NormText([string]$s) {
    if ($null -eq $s) { return '' }
    return ($s -replace '\s', '')
}

# exact 比较：去空白后全等；或者只差一小段行首噪声（图标被 OCR 认成数字/字母，<=3 个非中文）
function H-ExactMatch([string]$text, [string]$want) {
    $t = H-NormText $text
    $w = H-NormText $want
    if (-not $w) { return $false }
    if ($t -eq $w) { return $true }
    if ($t.EndsWith($w)) {
        $pre = $t.Substring(0, $t.Length - $w.Length)
        if ($pre.Length -le 3 -and ($pre -notmatch '[\u4e00-\u9fff]')) { return $true }
    }
    return $false
}

function H-Activate([string]$title, [int]$index = 0) {
    $m = @(H-MatchWindowItems $title)
    if ($m.Count -eq 0) { return $null }
    if ($index -lt 0 -or $index -ge $m.Count) { return $null }
    $h = [IntPtr]$m[$index].hwnd
    [void][HandsNative]::ShowWindow($h, 9)
    [void][HandsNative]::SetForegroundWindow($h)
    Start-Sleep -Milliseconds 250
    return $m[$index].title
}

function H-WindowRect([string]$title, [int]$index = 0) {
    $m = @(H-MatchWindowItems $title)
    if ($m.Count -eq 0) { return $null }
    if ($index -lt 0 -or $index -ge $m.Count) { return $null }
    $r = New-Object HandsNative+RECT
    $ok = [HandsNative]::GetWindowRect([IntPtr]$m[$index].hwnd, [ref]$r)
    if (-not $ok) { return $null }
    $w = $r.Right - $r.Left; $h = $r.Bottom - $r.Top
    if ($w -le 0 -or $h -le 0) { return $null }
    return [pscustomobject]@{ x = $r.Left; y = $r.Top; w = $w; h = $h }
}

function H-Elevated([string]$title, [int]$index = 0) {
    $m = @(H-MatchWindowItems $title)
    if ($m.Count -eq 0 -or $index -lt 0 -or $index -ge $m.Count) { return $null }
    $pid2 = 0
    [void][HandsNative]::GetWindowThreadProcessId([IntPtr]$m[$index].hwnd, [ref]$pid2)
    if ($pid2 -eq 0) { return $null }
    $h = [HandsNative]::OpenProcess(0x1000, $false, $pid2)   # PROCESS_QUERY_LIMITED_INFORMATION
    if ($h -eq [IntPtr]::Zero) { return 'unknown' }          # 打不开进程 → 读不到令牌
    try {
        $tok = [IntPtr]::Zero
        if (-not [HandsNative]::OpenProcessToken($h, 0x0008, [ref]$tok)) { return 'unknown' }   # TOKEN_QUERY
        try {
            $val = 0; $ret = 0
            # TokenElevation = 20, TOKEN_ELEVATION = DWORD (0=未提权, 非0=已提权)
            if (-not [HandsNative]::GetTokenInformation($tok, 20, [ref]$val, 4, [ref]$ret)) { return 'unknown' }
            if ($val -ne 0) { return 'elevated' } else { return 'not elevated' }
        } finally { if ($tok -ne [IntPtr]::Zero) { [void][HandsNative]::CloseHandle($tok) } }
    } finally { [void][HandsNative]::CloseHandle($h) }
}
