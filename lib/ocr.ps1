# hands/lib/ocr.ps1 — Windows 自带 OCR（WinRT），返回带坐标的文字行
Add-Type -AssemblyName System.Runtime.WindowsRuntime
$null = [Windows.Media.Ocr.OcrEngine, Windows.Foundation, ContentType=WindowsRuntime]
$null = [Windows.Storage.StorageFile, Windows.Storage, ContentType=WindowsRuntime]
$null = [Windows.Graphics.Imaging.BitmapDecoder, Windows.Graphics.Imaging, ContentType=WindowsRuntime]
$null = [Windows.Graphics.Imaging.SoftwareBitmap, Windows.Graphics.Imaging, ContentType=WindowsRuntime]
$null = [Windows.Storage.Streams.IRandomAccessStream, Windows.Storage.Streams, ContentType=WindowsRuntime]

$_hAsTask = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]
function H-_Await($winrtTask, $resultType) {
    $asTask = $_hAsTask.MakeGenericMethod($resultType)
    $netTask = $asTask.Invoke($null, @($winrtTask))
    $netTask.Wait(-1) | Out-Null
    $netTask.Result
}

function H-Ocr([string]$path, [string]$find = "") {
    $file = H-_Await ([Windows.Storage.StorageFile]::GetFileFromPathAsync($path)) ([Windows.Storage.StorageFile])
    $stream = H-_Await ($file.OpenAsync([Windows.Storage.FileAccessMode]::Read)) ([Windows.Storage.Streams.IRandomAccessStream])
    $decoder = H-_Await ([Windows.Graphics.Imaging.BitmapDecoder]::CreateAsync($stream)) ([Windows.Graphics.Imaging.BitmapDecoder])
    $sb = H-_Await ($decoder.GetSoftwareBitmapAsync()) ([Windows.Graphics.Imaging.SoftwareBitmap])
    $engine = [Windows.Media.Ocr.OcrEngine]::TryCreateFromUserProfileLanguages()
    if ($null -eq $engine) { throw "NO OCR ENGINE" }
    $res = H-_Await ($engine.RecognizeAsync($sb)) ([Windows.Media.Ocr.OcrResult])

    $rows = @()
    foreach ($line in $res.Lines) {
        $x1 = ($line.Words | ForEach-Object { $_.BoundingRect.X } | Measure-Object -Minimum).Minimum
        $y1 = ($line.Words | ForEach-Object { $_.BoundingRect.Y } | Measure-Object -Minimum).Minimum
        $x2 = ($line.Words | ForEach-Object { $_.BoundingRect.X + $_.BoundingRect.Width } | Measure-Object -Maximum).Maximum
        $y2 = ($line.Words | ForEach-Object { $_.BoundingRect.Y + $_.BoundingRect.Height } | Measure-Object -Maximum).Maximum
        $rows += [pscustomobject]@{
            text = $line.Text
            x1 = [int]$x1; y1 = [int]$y1; x2 = [int]$x2; y2 = [int]$y2
            cx = [int](($x1 + $x2) / 2); cy = [int](($y1 + $y2) / 2)
        }
    }
    if ($find -ne "") {
        $f = ($find -replace '\s', '')
        $rows = @($rows | Where-Object { (($_.text -replace '\s', '') -like "*$f*") })
    }
    return $rows
}
