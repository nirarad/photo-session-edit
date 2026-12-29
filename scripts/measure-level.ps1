# Measures the tilt of straight lines in uncropped photos, in degrees. Positive = the scene leans clockwise.
# VLeft, VMid, VRight are vertical lines by region, Horiz is horizontal lines. The c columns are confidence, below about 3 is weak.
# If left and right lean opposite ways, that is perspective, not tilt.
param([Parameter(Mandatory)][string]$Folder, [string[]]$Only)
. "$PSScriptRoot\common.ps1"
Import-Tool LevelTools
foreach ($f in Get-Picture $Folder $Only) {
  $m = [LevelTools]::Measure($f.FullName)
  [pscustomobject]@{ Photo = $f.BaseName; VLeft = $m[0]; cL = $m[1]; VMid = $m[2]; cM = $m[3]; VRight = $m[4]; cR = $m[5]; Horiz = $m[6]; cH = $m[7] }
}
