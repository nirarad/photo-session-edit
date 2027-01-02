# Proves that a protected area did not change. White in the mask = protected. Without a mask, compares the whole picture.
# -Allow: 'left,top,right,bottom' boxes (fractions) that were meant to change. Everything outside them must be the same.
# A new JPEG save alone gives an average below 1 and only a few larger differences.
param([Parameter(Mandatory)][string]$Before, [Parameter(Mandatory)][string]$After, [string]$Mask, [switch]$OutsideMask, [string[]]$Allow, [int]$Limit = 10)
. "$PSScriptRoot\common.ps1"
Import-Tool CheckTools
$Allow = @(Expand-List $Allow ';'); if ($Allow -and $Mask) { throw 'Pass either -Mask or -Allow.' }
$Before = (Resolve-Path -LiteralPath $Before).ProviderPath; $After = (Resolve-Path -LiteralPath $After).ProviderPath; $temp = $null
try {
  if ($Allow) {
    $boxes = @($Allow | ForEach-Object { , (ConvertTo-Box $_) }); $im = Open-Upright $Before; $w = $im.Width; $h = $im.Height; $im.Dispose()
    $b = New-Object Drawing.Bitmap $w, $h, ([Drawing.Imaging.PixelFormat]::Format24bppRgb); $g = [Drawing.Graphics]::FromImage($b); $g.Clear([Drawing.Color]::White)
    foreach ($q in $boxes) { $g.FillRectangle([Drawing.Brushes]::Black, [int][Math]::Floor($q[0] * $w), [int][Math]::Floor($q[1] * $h), [int][Math]::Ceiling(($q[2] - $q[0]) * $w) + 1, [int][Math]::Ceiling(($q[3] - $q[1]) * $h) + 1) }
    $temp = Join-Path ([IO.Path]::GetTempPath()) ('pse_' + [guid]::NewGuid().ToString('N') + '.png'); $b.Save($temp); $g.Dispose(); $b.Dispose(); $Mask = $temp
  } elseif ($Mask) { $Mask = (Resolve-Path -LiteralPath $Mask).ProviderPath }
  $d = [CheckTools]::Difference($Before, $After, $(if ($Mask) { $Mask } else { [NullString]::Value }), (-not $OutsideMask), $Limit)
} finally { if ($temp -and (Test-Path -LiteralPath $temp)) { Remove-Item -LiteralPath $temp } }
$ok = $d[0] -lt 1.5 -and $d[2] -lt 0.05
"$(if ($ok) { 'UNCHANGED' } else { 'CHANGED' }): average difference $([Math]::Round($d[0], 2)), largest $($d[1]), over $Limit in $([Math]::Round($d[2], 3))% of the area (0-255 scale)"
