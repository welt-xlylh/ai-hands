# hands/tests/run.ps1 — 简易自测
$ErrorActionPreference = 'Continue'
$hands = Join-Path (Split-Path $PSScriptRoot -Parent) 'hands.ps1'
$ps5 = 'C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe'
$fail = 0
function Check([string]$name, [bool]$ok, [string]$detail = "") {
    if ($ok) { Write-Output ("PASS  {0} {1}" -f $name, $detail) }
    else { Write-Output ("FAIL  {0} {1}" -f $name, $detail); $script:fail++ }
}

# 0. 所有 .ps1 必须带 UTF-8 BOM（PS 5.1 否则会把中文按 ANSI 解码）
$rootP = Split-Path $PSScriptRoot -Parent
$noBom = @()
Get-ChildItem $rootP -Recurse -Filter *.ps1 | ForEach-Object {
    $b = [System.IO.File]::ReadAllBytes($_.FullName)
    if (-not ($b.Length -ge 3 -and $b[0] -eq 0xEF -and $b[1] -eq 0xBB -and $b[2] -eq 0xBF)) { $noBom += $_.Name }
}
Check 'bom' ($noBom.Count -eq 0) ("missing: " + ($noBom -join ','))

# 1. help
$o = & $ps5 -NoProfile -ExecutionPolicy Bypass -File $hands help 2>&1 | Out-String
Check 'help' ($o -match 'ocrclick|click') "len=$($o.Length)"

# 2. windows
$o = & $ps5 -NoProfile -ExecutionPolicy Bypass -File $hands windows 2>&1 | Out-String
Check 'windows' ($o.Length -gt 10) "lines=$((($o -split "`n").Count))"

# 3. shot
$png = & $ps5 -NoProfile -ExecutionPolicy Bypass -File $hands shot 2>&1 | Select-Object -Last 1
Check 'shot' ((Test-Path $png) -and ((Get-Item $png).Length -gt 10000)) $png

# 4. ocr on that screenshot (找开始菜单/任务栏上的字——找得到任意行即算过)
$o = & $ps5 -NoProfile -ExecutionPolicy Bypass -File $hands ocr --image $png 2>&1 | Out-String
Check 'ocr' ($o -match 'center=') "lines=$((($o -split "`n" | Where-Object { $_ -match 'center=' }) | Measure-Object).Count)"
Remove-Item $png -Force -ErrorAction SilentlyContinue

# 5. notepad roundtrip
$t = Join-Path $env:TEMP ("hands-test-" + [guid]::NewGuid().ToString('N').Substring(0,6) + ".txt")
Set-Content -Path $t -Value '' -Encoding UTF8
Start-Process notepad $t
Start-Sleep -Seconds 2
$steps = Join-Path $env:TEMP "hands-test-steps.json"
@'
[
  { "op": "activate", "title": "hands-test-" },
  { "op": "wait", "ms": 400 },
  { "op": "paste", "text": "小湛的手 自测" },
  { "op": "key", "key": "{ENTER}" },
  { "op": "key", "key": "^s" },
  { "op": "wait", "ms": 500 }
]
'@ | Set-Content -Path $steps -Encoding UTF8
$o = & $ps5 -NoProfile -ExecutionPolicy Bypass -File $hands act --file $steps 2>&1 | Out-String
$content = (Get-Content $t -Raw -Encoding UTF8)
Check 'notepad-act' ($content -match '小湛的手 自测') ("content=" + $content.Trim())
Get-Process notepad -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowTitle -match 'hands-test-' } | Stop-Process -Force
Remove-Item $t, $steps -Force -ErrorAction SilentlyContinue

Write-Output ""
if ($fail -eq 0) { Write-Output "ALL PASS" ; exit 0 } else { Write-Output "$fail FAILED"; exit 1 }
