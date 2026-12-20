# hands — 小湛的手：看屏幕、点鼠标、敲键盘、读界面
# 用法： powershell -NoProfile -ExecutionPolicy Bypass -File hands.ps1 <cmd> [--opt val]
param(
    [Parameter(Position = 0)][string]$Cmd = "help",
    [Parameter(ValueFromRemainingArguments = $true)]$Rest
)
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
. "$root\lib\core.ps1"
. "$root\lib\uia.ps1"
. "$root\lib\ocr.ps1"
. "$root\lib\act.ps1"

$opts = @{}
$pos = @()
for ($i = 0; $i -lt $Rest.Count; $i++) {
    $tok = [string]$Rest[$i]
    if ($tok -like '--*') {
        $k = $tok.Substring(2)
        if (($i + 1 -lt $Rest.Count) -and ([string]$Rest[$i + 1] -notlike '--*')) {
            $opts[$k] = [string]$Rest[$i + 1]; $i++
        } else { $opts[$k] = 'true' }
    } else { $pos += $tok }
}
function O([string]$k, $d = $null) { if ($opts.ContainsKey($k)) { return $opts[$k] } else { return $d } }
function J($o) { return ($o | ConvertTo-Json -Depth 5 -Compress) }

# 解析 --region "x,y,w,h"
function GetRegion([string]$s) {
    if (-not $s) { return $null }
    $p = $s -split ','
    if ($p.Count -ne 4) { return $null }
    return [pscustomobject]@{ x = [int]$p[0]; y = [int]$p[1]; w = [int]$p[2]; h = [int]$p[3] }
}

# 按 --region / --window 限定截图+OCR；返回命中（坐标已换算回全屏）
function FindText([string]$text, [string]$win = '', [int]$index = 0, $region = $null) {
    $rect = $null
    if ($region) { $rect = $region }
    elseif ($win) { $rect = H-WindowRect $win $index }
    if ($rect) {
        if ($rect.w -le 0 -or $rect.h -le 0) { return @() }
        $png = H-ShotRegion $rect.x $rect.y $rect.w $rect.h
        $hits = @(H-Ocr $png $text)
        Remove-Item $png -Force -ErrorAction SilentlyContinue
        $out = @()
        foreach ($h in $hits) {
            $out += [pscustomobject]@{ text = $h.text; x1 = $h.x1 + $rect.x; y1 = $h.y1 + $rect.y; x2 = $h.x2 + $rect.x; y2 = $h.y2 + $rect.y; cx = $h.cx + $rect.x; cy = $h.cy + $rect.y }
        }
        return $out
    }
    $png = H-Shot
    $hits = @(H-Ocr $png $text)
    Remove-Item $png -Force -ErrorAction SilentlyContinue
    return $hits
}

switch ($Cmd.ToLower()) {
    'help' {
        @"
hands — 看屏幕、点鼠标、敲键盘、读界面

  shot   [path]                                 截全屏（不写路径就存临时文件）
  windows                                       列出顶层窗口标题
  activate --title <子串> [--index N]           把第 N 个匹配的窗口切到前面
  click  --x N --y N [--times 2]                坐标点击
  click  --text <文字> [--window <子串>] [--exact] [--nth N] [--region x,y,w,h]
                                              OCR 找到文字后点它；--exact 整行相等；多命中按 y 排序取第 N 个（默认 0）
  click  --control <控件名> --window <标题> [--index N]   UIA 找控件后点它
  move   --x N --y N
  scroll --x N --y N --amount N [--horizontal]   滚轮（正数向上，负数向下）
  drag   --x1 N --y1 N --x2 N --y2 N [--steps 12] 拖拽
  waitfor --text <文字> [--timeout 5000] [--window <子串>] [--exact] [--region x,y,w,h]  等文字出现
  type   --text <文字>                           粘贴式输入（中文可用）
  key    --key <SendKeys>                        ^s 回车 {ENTER}
  wait   --ms N
  uia    --window <子串> [--depth 6] [--index N] [--json]  读控件树
  ocr    --image <png> [--find <文字>] [--json]
  elevated --window <子串> [--index N]          目标窗口是否管理员权限
  act    --file <steps.json>                     批量执行
"@
    }
    'shot' {
        $p = if ($pos.Count -gt 0) { $pos[0] } else { "" }
        $p = H-Shot $p
        Write-Output $p
    }
    'windows' {
        H-Windows | ForEach-Object { Write-Output ("{0}`t{1}" -f $_.hwnd, $_.title) }
    }
    'activate' {
        $idx = [int](O 'index' 0)
        $m = @(H-MatchWindowItems ([string](O 'title' '')))
        if ($m.Count -gt 1) { Write-Output ("MULTIPLE ({0}) — 用 --index 选：{1}" -f $m.Count, (($m | ForEach-Object { $_.title }) -join ' | ')) }
        $t = H-Activate ([string](O 'title' '')) $idx
        if ($t) { Write-Output "ok $t" } else { Write-Output "NOT FOUND"; exit 1 }
    }
    'move' { H-Move ([int](O 'x' 0)) ([int](O 'y' 0)); Write-Output ("ok {0},{1}" -f (O 'x'), (O 'y')) }
    'scroll' {
        $horiz = $opts.ContainsKey('horizontal')
        H-Scroll ([int](O 'x' 0)) ([int](O 'y' 0)) ([int](O 'amount' 0)) $horiz
        Write-Output ("ok scroll {0}" -f (O 'amount' 0))
    }
    'drag' {
        H-Drag ([int](O 'x1' 0)) ([int](O 'y1' 0)) ([int](O 'x2' 0)) ([int](O 'y2' 0)) ([int](O 'steps' 12))
        Write-Output ("ok drag {0},{1} -> {2},{3}" -f (O 'x1'), (O 'y1'), (O 'x2'), (O 'y2'))
    }
    'waitfor' {
        $want = [string](O 'text' '')
        $timeout = [int](O 'timeout' 5000)
        if (-not $want) { Write-Output "need --text"; exit 1 }
        $reg = GetRegion ([string](O 'region' ''))
        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        $found = $null
        while ($sw.ElapsedMilliseconds -lt $timeout) {
            $hits = @(FindText $want ([string](O 'window' '')) ([int](O 'index' 0)) $reg)
            if ($opts.ContainsKey('exact')) { $hits = @($hits | Where-Object { H-ExactMatch $_.text $want }) }
            if ($hits.Count -gt 0) { $found = @($hits | Sort-Object cy)[0]; break }
            Start-Sleep -Milliseconds 300
        }
        if ($found) { Write-Output ("ok {0},{1} after {2}ms" -f $found.cx, $found.cy, $sw.ElapsedMilliseconds) }
        else { Write-Output ("TIMEOUT {0}ms: {1}" -f $timeout, $want); exit 1 }
    }
    'click' {
        if ($opts.ContainsKey('text')) {
            $want = [string]$opts['text']
            $reg = GetRegion ([string](O 'region' ''))
            $hits = @(FindText $want ([string](O 'window' '')) ([int](O 'index' 0)) $reg)
            if ($opts.ContainsKey('exact')) {
                $hits = @($hits | Where-Object { H-ExactMatch $_.text $want })
            }
            if ($hits.Count -eq 0) {
                # OCR 偶发漏字/带噪声，稍等重试一次
                Start-Sleep -Milliseconds 250
                $hits = @(FindText $want ([string](O 'window' '')) ([int](O 'index' 0)) $reg)
                if ($opts.ContainsKey('exact')) {
                    $hits = @($hits | Where-Object { H-ExactMatch $_.text $want })
                }
            }
            if ($hits.Count -eq 0) { Write-Output "NOT FOUND: $want"; exit 1 }
            $sorted = @($hits | Sort-Object cy)
            if ($sorted.Count -gt 1) {
                $nthShow = [int](O 'nth' 0)
                Write-Output ("MULTIPLE ({0}) — 取第 {1} 个（按 y 排序）；全部：" -f $sorted.Count, $nthShow)
                for ($i = 0; $i -lt $sorted.Count; $i++) { Write-Output ("  [{0}] '{1}' at {2},{3}" -f $i, $sorted[$i].text, $sorted[$i].cx, $sorted[$i].cy) }
            }
            $nth = [int](O 'nth' 0)
            if ($nth -lt 0 -or $nth -ge $sorted.Count) { Write-Output ("NTH OUT OF RANGE ({0} of {1})" -f $nth, $sorted.Count); exit 1 }
            H-Click $sorted[$nth].cx $sorted[$nth].cy 1
            Write-Output ("ok {0},{1}" -f $sorted[$nth].cx, $sorted[$nth].cy)
        } elseif ($opts.ContainsKey('control')) {
            $r = H-UiaFind ([string](O 'window' '')) ([string]$opts['control']) 8 ([int](O 'index' 0))
            if (-not $r) { Write-Output "NOT FOUND: $($opts['control'])"; exit 1 }
            H-Click $r.cx $r.cy 1
            Write-Output ("ok {0},{1}" -f $r.cx, $r.cy)
        } else {
            $n = 1; if ($opts.ContainsKey('times')) { $n = [int]$opts['times'] }
            H-Click ([int](O 'x' 0)) ([int](O 'y' 0)) $n
            Write-Output ("ok {0},{1}" -f (O 'x'), (O 'y'))
        }
    }
    'type' { H-Paste ([string](O 'text' '')); Write-Output "ok" }
    'key' { H-Key ([string](O 'key' '')); Write-Output "ok" }
    'wait' { Start-Sleep -Milliseconds ([int](O 'ms' 0)); Write-Output "ok" }
    'uia' {
        $idx = [int](O 'index' 0)
        $r = H-UiaTree ([string](O 'window' '')) ([int](O 'depth' 6)) $idx
        if (-not $r.found) { Write-Output "NO WINDOW (0 matches for '$([string](O 'window' ''))')"; exit 1 }
        if ($r.matchedCount -gt 1) { Write-Output ("MULTIPLE ({0}) — 用 --index 选：{1}" -f $r.matchedCount, ($r.matches -join ' | ')) }
        if ($r.index -ge $r.matchedCount -or $r.index -lt 0) { Write-Output "INDEX OUT OF RANGE ($($r.index) of $($r.matchedCount))"; exit 1 }
        if ($r.rows.Count -eq 0) { Write-Output "WINDOW FOUND, no visible controls"; exit 1 }
        if ($opts.ContainsKey('json')) { $r.rows | ForEach-Object { J $_ } }
        else { $r.rows | ForEach-Object { Write-Output ("{0}{1} '{2}' id='{3}' [{4},{5} {6}x{7}]" -f ('  ' * $_.depth), $_.type, $_.name, $_.id, $_.x, $_.y, $_.w, $_.h) } }
    }
    'ocr' {
        $img = [string](O 'image' '')
        if (-not $img) { Write-Output "need --image"; exit 1 }
        $rows = @(H-Ocr $img ([string](O 'find' '')))
        if ($rows.Count -eq 0) { Write-Output "NO MATCH"; exit 1 }
        if ($opts.ContainsKey('json')) { $rows | ForEach-Object { J $_ } }
        else { $rows | ForEach-Object { Write-Output ("{0} [{1},{2} {3}x{4}] center={5},{6}" -f $_.text, $_.x1, $_.y1, ($_.x2 - $_.x1), ($_.y2 - $_.y1), $_.cx, $_.cy) } }
    }
    'elevated' {
        $e = H-Elevated ([string](O 'window' '')) ([int](O 'index' 0))
        if ($null -eq $e) { Write-Output "NO WINDOW"; exit 1 }
        Write-Output $e
    }
    'act' {
        $f = [string](O 'file' '')
        if (-not $f) { Write-Output "need --file"; exit 1 }
        $steps = Get-Content -LiteralPath $f -Raw -Encoding UTF8 | ConvertFrom-Json
        H-Act $steps | ForEach-Object { Write-Output $_ }
    }
    default { Write-Output "unknown command '$Cmd' — try: hands help"; exit 1 }
}
