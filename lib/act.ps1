# hands/lib/act.ps1 — 批量动作执行器
function H-Act([object]$actions) {
    $log = New-Object System.Collections.Generic.List[string]
    foreach ($a in $actions) {
        try {
            switch ($a.op) {
                'wait'     { Start-Sleep -Milliseconds ([int]$a.ms); $log.Add("wait $($a.ms)") }
                'activate' {
                    $t = H-Activate ([string]$a.title)
                    if ($t) { $log.Add("activate '$t' ok") } else { $log.Add("activate '$($a.title)' NOT FOUND") }
                }
                'click'    {
                    $n = 1; if ($a.PSObject.Properties.Name -contains 'times') { $n = [int]$a.times }
                    H-Click ([int]$a.x) ([int]$a.y) $n
                    $log.Add("click $($a.x),$($a.y) x$n")
                }
                'move'     { H-Move ([int]$a.x) ([int]$a.y); $log.Add("move $($a.x),$($a.y)") }
                'scroll'   {
                    $hz = $false; if ($a.PSObject.Properties.Name -contains 'horizontal') { $hz = [bool]$a.horizontal }
                    H-Scroll ([int]$a.x) ([int]$a.y) ([int]$a.amount) $hz
                    $log.Add("scroll $($a.amount) at $($a.x),$($a.y)")
                }
                'drag'     {
                    $st = 12; if ($a.PSObject.Properties.Name -contains 'steps') { $st = [int]$a.steps }
                    H-Drag ([int]$a.x1) ([int]$a.y1) ([int]$a.x2) ([int]$a.y2) $st
                    $log.Add("drag $($a.x1),$($a.y1) -> $($a.x2),$($a.y2)")
                }
                'paste'    { H-Paste ([string]$a.text); $log.Add("paste len=$(([string]$a.text).Length)") }
                'key'      { H-Key ([string]$a.key); $log.Add("key $($a.key)") }
                'uia-click' {
                    $d = 8; if ($a.PSObject.Properties.Name -contains 'depth') { $d = [int]$a.depth }
                    $ix = 0; if ($a.PSObject.Properties.Name -contains 'index') { $ix = [int]$a.index }
                    $r = H-UiaFind ([string]$a.title) ([string]$a.name) $d $ix
                    if ($r) { H-Click $r.cx $r.cy 1; $log.Add("uia-click '$($r.name)' -> $($r.cx),$($r.cy)") }
                    else { $log.Add("uia-click '$($a.name)' NOT FOUND") }
                }
                'ocrclick' {
                    $hits = @()
                    $win = ''; if ($a.PSObject.Properties.Name -contains 'window') { $win = [string]$a.window }
                    $reg = $null
                    if ($a.PSObject.Properties.Name -contains 'region') {
                        $pp = ([string]$a.region) -split ','
                        if ($pp.Count -eq 4) { $reg = [pscustomobject]@{ x = [int]$pp[0]; y = [int]$pp[1]; w = [int]$pp[2]; h = [int]$pp[3] } }
                    }
                    $rect = $null
                    if ($reg) { $rect = $reg } elseif ($win) { $rect = H-WindowRect $win }
                    if ($rect) {
                        $png = H-ShotRegion $rect.x $rect.y $rect.w $rect.h
                        foreach ($h in @(H-Ocr $png ([string]$a.text))) {
                            $hits += [pscustomobject]@{ text = $h.text; cx = $h.cx + $rect.x; cy = $h.cy + $rect.y }
                        }
                    } else {
                        $png = H-Shot
                        $hits = @(H-Ocr $png ([string]$a.text))
                    }
                    Remove-Item $png -Force -ErrorAction SilentlyContinue
                    if (($a.PSObject.Properties.Name -contains 'exact') -and $a.exact) {
                        $hits = @($hits | Where-Object { H-ExactMatch $_.text ([string]$a.text) })
                    }
                    $hits = @($hits | Sort-Object cy)
                    $nth = 0; if ($a.PSObject.Properties.Name -contains 'nth') { $nth = [int]$a.nth }
                    if ($hits.Count -gt 0) {
                        if ($nth -lt 0 -or $nth -ge $hits.Count) { $log.Add("ocrclick '$($a.text)' NTH OUT OF RANGE ($nth of $($hits.Count))") }
                        else {
                            H-Click $hits[$nth].cx $hits[$nth].cy 1
                            $log.Add("ocrclick '$($a.text)' -> $($hits[$nth].cx),$($hits[$nth].cy)")
                        }
                    } else { $log.Add("ocrclick '$($a.text)' NOT FOUND") }
                }
                'shot'     {
                    $p = if ($a.path) { [string]$a.path } else { Join-Path $env:TEMP "hands-shot.png" }
                    $p = H-Shot $p
                    $log.Add("shot $p")
                }
                default    { $log.Add("unknown op '$($a.op)'") }
            }
        } catch {
            $log.Add("ERR op=$($a.op): $($_.Exception.Message)")
        }
    }
    return $log
}
