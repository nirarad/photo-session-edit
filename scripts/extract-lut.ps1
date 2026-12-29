# Builds a .cube LUT that moves the colors of neutral renders toward the reference pictures, then checks it.
param(
  [Parameter(Mandatory)][string]$SourceRenders,   # neutral renders of 6 to 12 typical photos
  [Parameter(Mandatory)][string[]]$References,    # folders or single JPEG / PNG files
  [Parameter(Mandatory)][string]$OutCube,
  [string[]]$Only,                                 # use only these source renders
  # Areas to ignore in every reference, as "left,top,right,bottom" fractions (screenshot overlays, black bars, captions).
  [string[]]$Exclude,
  [ValidateRange(0,1)][double]$ColorStrength = 0.7,
  [ValidateRange(0,1)][double]$ToneStrength = 0.35,
  [string]$PreviewDir,                             # optional folder for small previews
  # Lit skin in the source renders, 'PHOTO:Person:left,top,right,bottom'. Reports how the LUT changes these real people.
  [string[]]$Skin
)
. "$PSScriptRoot\common.ps1"
Import-Tool LutTools
$src = [string[]](Get-Picture $SourceRenders $Only | ForEach-Object FullName); $ref = [string[]](Get-Picture $References | ForEach-Object FullName)
if (-not $src -or -not $ref) { throw 'Need at least one source render and one reference picture.' }
$ex = New-Object 'double[][]' @($Exclude | Where-Object { $_ }).Count
New-Parent $OutCube; $OutCube = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutCube)
$i = 0; foreach ($e in $Exclude) { if ($e) { $ex[$i++] = ConvertTo-Box $e } }
"$($src.Count) source renders, $($ref.Count) references"
[LutTools]::Build($src, $ref, $ex, $OutCube, $ColorStrength, $ToneStrength, 33)
'Neutral light only, colored light needs -Skin:'; [LutTools]::Check($OutCube)
foreach ($r in Expand-List $Skin ';') {
  $photo, $person, $box = Split-Region $r 3; $p = Find-Picture $SourceRenders $photo; if (-not $p) { throw "$photo is not in $SourceRenders" }
  $t = Join-Path ([IO.Path]::GetTempPath()) ('pse_' + [guid]::NewGuid().ToString('N') + '.jpg')
  try { [LutTools]::Preview($p, $OutCube, $t, 3000); $a = [LutTools]::Skin($p, (ConvertTo-Box $box)); $z = [LutTools]::Skin($t, (ConvertTo-Box $box)) } finally { if (Test-Path -LiteralPath $t) { Remove-Item -LiteralPath $t } }
  $cool = $z[2] -ge 200 -and $z[2] -lt 345
  "$(if ($cool -and $z[1] -gt 1.15 * $a[1]) { 'PROBLEM ' })$photo $person`: hue $([Math]::Round($a[2])) -> $([Math]::Round($z[2])), color strength $([Math]::Round($a[1], 3)) -> $([Math]::Round($z[1], 3))$(if ($cool) { ', blue or violet light on the skin' + $(if ($z[1] -gt 1.15 * $a[1]) { ' gets stronger. Lower ColorStrength, or plan skin masks' }) })"
}
if ($PreviewDir) {
  $PreviewDir = New-Folder $PreviewDir
  foreach ($s in $src) { [LutTools]::Preview($s, $OutCube, (Join-Path $PreviewDir ([IO.Path]::GetFileNameWithoutExtension($s) + '.jpg')), 900) }
}
$OutCube
