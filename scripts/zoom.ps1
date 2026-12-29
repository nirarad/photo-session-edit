# Close-ups for checking faces, hands, halos and edges. -Regions: 'PHOTO:left,top,right,bottom' as fractions of the picture.
# With several folders, each region is shown from every folder, side by side. Several regions through "powershell -File": separate them with ;
# Each cell shows its scale. -Actual shows one photo pixel per screen pixel. A region larger than the cell shows its center.
param([Parameter(Mandatory)][string[]]$Folders, [Parameter(Mandatory)][string[]]$Regions, [Parameter(Mandatory)][string]$OutFile, [int]$Cell = 0, [int]$PerRow = 0, [switch]$Actual)
. "$PSScriptRoot\common.ps1"
$Folders = Expand-List $Folders; $Regions = Expand-List $Regions ';'; if ($Cell -le 0) { $Cell = if ($Actual) { 800 } else { 420 } }
if ($PerRow -le 0) { $PerRow = [Math]::Max($Folders.Count, [Math]::Floor(1680 / $Cell / $Folders.Count) * $Folders.Count) }
$n = $Folders.Count * $Regions.Count; $cols = [Math]::Min($PerRow, $n); $rows = [int][Math]::Ceiling($n / $PerRow)
$b = New-Object Drawing.Bitmap ([int]($cols * $Cell)), ([int]($rows * $Cell)); $g = [Drawing.Graphics]::FromImage($b); $g.InterpolationMode = 'HighQualityBicubic'; $g.Clear([Drawing.Color]::FromArgb(70, 70, 70))
$font = New-Object Drawing.Font 'Arial', 11; $i = 0
foreach ($r in $Regions) {
  $photo, $box = Split-Region $r 2; $q = ConvertTo-Box $box
  foreach ($f in $Folders) {
    $p = Find-Picture $f $photo; $x = ($i % $PerRow) * $Cell; $y = [Math]::Floor($i / $PerRow) * $Cell; $i++
    if (-not $p) { $g.DrawString("$photo missing", $font, [Drawing.Brushes]::White, [single]$x, [single]$y); continue }
    $im = Open-Upright $p
    $src = New-Object Drawing.RectangleF ($q[0] * $im.Width), ($q[1] * $im.Height), (($q[2] - $q[0]) * $im.Width), (($q[3] - $q[1]) * $im.Height)
    $z = [Math]::Min(($Cell - 6) / $src.Width, ($Cell - 6) / $src.Height)
    if ($Actual) { $z = 1; $cw = [Math]::Min($src.Width, $Cell - 6); $ch = [Math]::Min($src.Height, $Cell - 6); $src = New-Object Drawing.RectangleF ([int]($src.X + ($src.Width - $cw) / 2)), ([int]($src.Y + ($src.Height - $ch) / 2)), ([int]$cw), ([int]$ch) }
    $g.DrawImage($im, (New-Object Drawing.RectangleF $x, $y, ($src.Width * $z), ($src.Height * $z)), $src, 'Pixel'); $g.DrawString("$photo  $([Math]::Round($z * 100))%", $font, [Drawing.Brushes]::White, [single]$x, [single]$y); $im.Dispose()
  }
}
Save-Jpeg $b $OutFile 92; "$OutFile  $($b.Width)x$($b.Height)"; $g.Dispose(); $b.Dispose()
