# Shows where local masks change a photo. Compares renders made with and without -NoMasks, with the same crop and size.
# Per region: without masks | with masks | change (black = untouched, brighter = more, x4).
# Only what the mask was meant for may light up. A glow on the wall, sky or floor around it is a halo.
param([Parameter(Mandatory)][string]$Plain, [Parameter(Mandatory)][string]$Masked, [Parameter(Mandatory)][string[]]$Regions, [Parameter(Mandatory)][string]$OutFile, [int]$Cell = 500)
. "$PSScriptRoot\common.ps1"
Import-Tool CheckTools; $Regions = Expand-List $Regions ';'
$b = New-Object Drawing.Bitmap (3 * ($Cell + 6)), ($Regions.Count * ($Cell + 6)); $g = [Drawing.Graphics]::FromImage($b); $g.Clear([Drawing.Color]::FromArgb(70, 70, 70)); $n = 0
foreach ($r in $Regions) {
  $photo, $box = Split-Region $r 2; $p = Find-Picture $Plain $photo; $m = Find-Picture $Masked $photo
  if (-not $p -or -not $m) { throw "$photo is missing in one of the folders." }
  [CheckTools]::HaloRow($g, $n * ($Cell + 6), $p, $m, (ConvertTo-Box $box), $Cell); $n++
}
Save-Jpeg $b $OutFile 90; $g.Dispose(); $b.Dispose(); $OutFile
