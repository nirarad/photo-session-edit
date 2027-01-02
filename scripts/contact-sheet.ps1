# Builds one review picture from many photos. With several folders, the versions of each photo stand side by side.
# Large sets are split into sheets of -PerSheet photos, numbered _1, _2 and so on.
# -Folders can also be a list of single pictures with any names, shown in one row, for example camera picture, edit, reference. -Labels names them.
param(
  [Parameter(Mandatory)][string[]]$Folders,
  [Parameter(Mandatory)][string]$OutFile,
  [string[]]$Only,
  [string[]]$Labels,
  [int]$Cell = 420,
  [int]$PerRow = 0,        # photos per row. 0 = chosen so the sheet is at most about 1600 pixels wide
  [int]$PerSheet = 12,
  [ValidateSet('Color', 'Gray', 'Blur')][string]$View = 'Color'   # Gray = brightness only, Blur = large areas of light and color only
)
. "$PSScriptRoot\common.ps1"
$Folders = Expand-List $Folders; $Labels = Expand-List $Labels
if (-not @($Folders | Where-Object { Test-Path -LiteralPath $_ -PathType Container })) {
  $w = [Math]::Min(700, [Math]::Floor(1680 / $Folders.Count)); $ims = @($Folders | ForEach-Object { Convert-View (Open-Upright (Resolve-Path -LiteralPath $_).ProviderPath) $View })
  $z = @($ims | ForEach-Object { [Math]::Min(($w - 6) / $_.Width, 900 / $_.Height) }); $h = 0; for ($i = 0; $i -lt $ims.Count; $i++) { $h = [Math]::Max($h, [int]($ims[$i].Height * $z[$i])) }
  $b = New-Object Drawing.Bitmap ([int]($w * $ims.Count)), ($h + 24); $g = [Drawing.Graphics]::FromImage($b); $g.InterpolationMode = 'HighQualityBicubic'; $g.Clear([Drawing.Color]::FromArgb(70, 70, 70)); $font = New-Object Drawing.Font 'Arial', 12
  for ($i = 0; $i -lt $ims.Count; $i++) { $g.DrawImage($ims[$i], [int]($i * $w), 22, [int]($ims[$i].Width * $z[$i]), [int]($ims[$i].Height * $z[$i])); $g.DrawString($(if ($Labels[$i]) { $Labels[$i] } else { [IO.Path]::GetFileNameWithoutExtension($Folders[$i]) }), $font, [Drawing.Brushes]::White, [single]($i * $w), 2); $ims[$i].Dispose() }
  Save-Jpeg $b $OutFile 92; "$OutFile  $($b.Width)x$($b.Height)"; $g.Dispose(); $b.Dispose(); return
}
$names = @(Get-Picture $Folders[-1] $Only | ForEach-Object BaseName | Select-Object -Unique)
if (-not $names) { throw 'No pictures found.' }
$n = $Folders.Count
if ($PerRow -le 0) { $PerRow = [Math]::Max(1, [Math]::Floor(1680 / ($Cell * $n))) }
$font = New-Object Drawing.Font 'Arial', 11
$sheets = [Math]::Ceiling($names.Count / $PerSheet)
for ($s = 0; $s -lt $sheets; $s++) {
  $part = @($names | Select-Object -Skip ($s * $PerSheet) -First $PerSheet)
  $cols = [Math]::Min($PerRow, $part.Count); $pics = @(); $rowH = @()
  # Measure first, so wide photos do not leave empty bands.
  for ($i = 0; $i -lt $part.Count; $i++) {
    $row = [Math]::Floor($i / $PerRow); if ($rowH.Count -le $row) { $rowH += 0 }
    for ($k = 0; $k -lt $n; $k++) {
      $p = Find-Picture $Folders[$k] $part[$i]; if (-not $p) { continue }
      $im = Open-Upright $p; $z = [Math]::Min(($Cell - 6) / $im.Width, ($Cell - 6) / $im.Height); $w = [int]($im.Width * $z); $h = [int]($im.Height * $z); $im.Dispose()
      $pics += [pscustomobject]@{ Path = $p; X = (($i % $PerRow) * $n + $k) * $Cell; Row = $row; W = $w; H = $h; Text = "$($part[$i])$(if ($n -gt 1) { " [$($k + 1)]" })" }
      $rowH[$row] = [Math]::Max($rowH[$row], $h + 24)
    }
  }
  $b = New-Object Drawing.Bitmap ([int]($cols * $n * $Cell)), ([int]($rowH | Measure-Object -Sum).Sum)
  $g = [Drawing.Graphics]::FromImage($b); $g.InterpolationMode = 'HighQualityBicubic'; $g.Clear([Drawing.Color]::FromArgb(70, 70, 70))
  foreach ($q in $pics) {
    $y = 0; for ($r = 0; $r -lt $q.Row; $r++) { $y += $rowH[$r] }
    $im = Convert-View (Open-Upright $q.Path) $View; $g.DrawString($q.Text, $font, [Drawing.Brushes]::White, [single]$q.X, [single]$y); $g.DrawImage($im, [int]$q.X, [int]($y + 20), [int]$q.W, [int]$q.H); $im.Dispose()
  }
  $file = if ($sheets -eq 1) { $OutFile } else { [IO.Path]::Combine((Split-Path $OutFile -Parent), "$([IO.Path]::GetFileNameWithoutExtension($OutFile))_$($s + 1)$([IO.Path]::GetExtension($OutFile))") }
  Save-Jpeg $b $file; $size = "$($b.Width)x$($b.Height)"; $g.Dispose(); $b.Dispose(); "$file  $size"
}
