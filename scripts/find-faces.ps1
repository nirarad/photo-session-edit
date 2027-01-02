# Finds faces with the detector built into Windows. Runs on this computer, nothing is uploaded, and it costs no AI tokens.
# Writes a table for measure-skin.ps1 -Faces, and numbered sheets. It misses small, turned and covered faces and sometimes marks an object, so look at the sheets.
param([Parameter(Mandatory)][string]$Folder, [Parameter(Mandatory)][string]$OutFile, [string[]]$Only, [int]$MaxFaces = 12)
. "$PSScriptRoot\common.ps1"
Import-Tool CheckTools
if ($PSVersionTable.PSEdition -eq 'Core') { throw 'The Windows face detector needs Windows PowerShell 5.1 (powershell.exe).' }
Add-Type -AssemblyName System.Runtime.WindowsRuntime
[void][Windows.Media.FaceAnalysis.FaceDetector, Windows.Media.FaceAnalysis, ContentType = WindowsRuntime]
[void][Windows.Graphics.Imaging.SoftwareBitmap, Windows.Graphics.Imaging, ContentType = WindowsRuntime]
if (-not [Windows.Media.FaceAnalysis.FaceDetector]::IsSupported) { throw 'This Windows version has no face detector. Use boxes from select-subject.ps1 instead.' }
$asTask = [System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' } | Select-Object -First 1
function Wait-Operation($operation, [type]$type) { $k = $asTask.MakeGenericMethod($type).Invoke($null, @($operation)); $k.Wait(); , $k.Result }
$detector = Wait-Operation ([Windows.Media.FaceAnalysis.FaceDetector]::CreateAsync()) ([Windows.Media.FaceAnalysis.FaceDetector])
$listType = [Collections.Generic.IList``1].MakeGenericType([Windows.Media.FaceAnalysis.DetectedFace])
$files = @(Get-Picture $Folder $Only); if (-not $files) { throw 'No pictures found.' }
New-Parent $OutFile; $OutFile = [IO.Path]::GetFullPath($OutFile)
$view = Join-Path ([IO.Path]::GetTempPath()) ('pse_' + [guid]::NewGuid().ToString('N')); [void](New-Item -ItemType Directory $view)
try {
  $rows = @(); $none = @()
  foreach ($f in $files) {
    $w = 0; $h = 0; $gray = [CheckTools]::Gray($f.FullName, 1800, [ref]$w, [ref]$h)
    $picture = [Windows.Graphics.Imaging.SoftwareBitmap]::CreateCopyFromBuffer([Runtime.InteropServices.WindowsRuntime.WindowsRuntimeBufferExtensions]::AsBuffer($gray), [Windows.Graphics.Imaging.BitmapPixelFormat]::Gray8, $w, $h)
    $found = Wait-Operation ($detector.DetectFacesAsync($picture)) $listType; $picture.Dispose()
    # The largest face gets number 1.
    $faces = @($found | ForEach-Object { $_.FaceBox } | Sort-Object { - [double]$_.Width } | Select-Object -First $MaxFaces)
    if (-not $faces) { $none += $f.BaseName; continue }
    $im = Open-Upright $f.FullName; $z = [Math]::Min(1.0, 900 / [Math]::Max($im.Width, $im.Height)); $b = New-Object Drawing.Bitmap ([int]($im.Width * $z)), ([int]($im.Height * $z)); $g = [Drawing.Graphics]::FromImage($b); $g.DrawImage($im, 0, 0, $b.Width, $b.Height); $im.Dispose()
    $pen = New-Object Drawing.Pen ([Drawing.Color]::Yellow), 3; $font = New-Object Drawing.Font 'Arial', 20, ([Drawing.FontStyle]::Bold); $n = 0
    foreach ($q in $faces) {
      $n++; $x = $q.X / $w; $y = $q.Y / $h; $fw = $q.Width / $w; $fh = $q.Height / $h
      $row = [ordered]@{ Photo = $f.BaseName; Face = $n }
      $row.Box = (@($x, $y, ($x + $fw), ($y + $fh)) | ForEach-Object { ([double]$_).ToString('0.####', $Inv) }) -join ','
      # Cheeks and nose: skin without hair, forehead shine or background.
      $row.Skin = (@(($x + $fw * .25), ($y + $fh * .45), ($x + $fw * .75), ($y + $fh * .72)) | ForEach-Object { ([double]$_).ToString('0.####', $Inv) }) -join ','
      $row.Width = ([double]$fw).ToString('0.###', $Inv); $rows += [pscustomobject]$row
      $g.DrawRectangle($pen, [int]($x * $b.Width), [int]($y * $b.Height), [int]($fw * $b.Width), [int]($fh * $b.Height))
      $ty = [Math]::Max(0, [int]($y * $b.Height) - 30); $g.FillRectangle([Drawing.Brushes]::Black, [int]($x * $b.Width), $ty, 20 * "$n".Length + 8, 30); $g.DrawString("$n", $font, [Drawing.Brushes]::Yellow, [single]($x * $b.Width), [single]$ty)
    }
    $g.Dispose(); Save-Jpeg $b (Join-Path $view ($f.BaseName + '.jpg')); $b.Dispose()
  }
  $rows | Export-Csv -LiteralPath $OutFile -NoTypeInformation -Encoding UTF8
  "$($rows.Count) faces in $($files.Count - $none.Count) of $($files.Count) photos: $OutFile"
  if ($none) { "No face found, look yourself: $($none -join ', ')" }
  if ($rows) { & "$PSScriptRoot\contact-sheet.ps1" -Folders $view -OutFile ([IO.Path]::ChangeExtension($OutFile, '.jpg')) }
} finally { Remove-Item -LiteralPath $view -Recurse -Force }
