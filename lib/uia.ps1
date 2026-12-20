# hands/lib/uia.ps1 — 读窗口控件树 / 按控件名找
Add-Type -AssemblyName UIAutomationClient
Add-Type -AssemblyName UIAutomationTypes

function H-MatchWindows([string]$title) {
    $AE = [System.Windows.Automation.AutomationElement]
    $root = $AE::RootElement
    $wins = $root.FindAll([System.Windows.Automation.TreeScope]::Children, [System.Windows.Automation.Condition]::TrueCondition)
    $out = @()
    foreach ($w in $wins) {
        try { if ($w.Current.Name -like "*$title*") { $out += $w } } catch {}
    }
    return $out
}

function H-UiaTree([string]$title, [int]$maxDepth = 6, [int]$index = 0) {
    $wins = @(H-MatchWindows $title)
    $res = [pscustomobject]@{ found = $false; matchedCount = 0; matches = @(); index = $index; rows = @() }
    $res.matchedCount = $wins.Count
    $names = @()
    foreach ($w in $wins) { try { $names += $w.Current.Name } catch { $names += '' } }
    $res.matches = $names
    if ($wins.Count -eq 0) { return $res }
    $res.found = $true
    if ($index -lt 0 -or $index -ge $wins.Count) { return $res }
    $target = $wins[$index]

    $rows = New-Object System.Collections.Generic.List[object]
    function Walk($el, [int]$depth) {
        try {
            $c = $el.Current
            $rect = $c.BoundingRectangle
            $okRect = $true
            $x = $rect.X; $y = $rect.Y; $rw = $rect.Width; $rh = $rect.Height
            foreach ($v in @($x, $y, $rw, $rh)) {
                if ([double]::IsInfinity($v) -or [double]::IsNaN($v)) { $okRect = $false }
            }
            if ($okRect -and (-not $c.IsOffscreen) -and $rw -gt 0 -and $rh -gt 0 -and ($c.Name -or $c.AutomationId)) {
                $pats = @()
                try { foreach ($p in $el.GetSupportedPatterns()) { $pats += ($p.ProgrammaticName -replace '^PatternIdentifiers\.', '') } } catch {}
                $rows.Add([pscustomobject]@{
                    depth = $depth
                    type  = ($c.ControlType.ProgrammaticName -replace '^ControlType\.', '')
                    name  = $c.Name
                    id    = $c.AutomationId
                    x = [int]$x; y = [int]$y; w = [int]$rw; h = [int]$rh
                    cx = [int]($x + $rw / 2); cy = [int]($y + $rh / 2)
                    patterns = ($pats -join ',')
                })
            }
        } catch { }
        if ($depth -ge $maxDepth) { return }
        $kids = $null
        try { $kids = $el.FindAll([System.Windows.Automation.TreeScope]::Children, [System.Windows.Automation.Condition]::TrueCondition) } catch { return }
        if ($null -eq $kids) { return }
        foreach ($k in $kids) { Walk $k ($depth + 1) }
    }
    Walk $target 0
    $res.rows = @($rows.ToArray())
    return $res
}

function H-UiaFind([string]$title, [string]$name, [int]$maxDepth = 8, [int]$index = 0) {
    $r = H-UiaTree $title $maxDepth $index
    if (-not $r.found -or $r.rows.Count -eq 0) { return $null }
    foreach ($row in $r.rows) { if ($row.name -like "*$name*") { return $row } }
    return $null
}
