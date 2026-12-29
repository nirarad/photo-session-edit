# Reports skin color per person, for comparing people and photos with each other. It is not a target to force.
# -Regions: 'PHOTO:Person:left,top,right,bottom' as fractions of the picture. Pick lit skin only, without hair or background.
param([Parameter(Mandatory)][string]$Folder, [Parameter(Mandatory)][string[]]$Regions)
. "$PSScriptRoot\common.ps1"
Import-Tool LutTools; $Regions = Expand-List $Regions ';'
foreach ($r in $Regions) {
  $photo, $person, $box = Split-Region $r 3; $p = Find-Picture $Folder $photo; if (-not $p) { throw "$photo is not in $Folder" }
  $v = [LutTools]::Skin($p, (ConvertTo-Box $box))
  # Natural skin of every depth sits near hue 30-75. Hue 200-340 means blue, violet or magenta light dominates.
  $note = if ($v[1] -lt 0.02) { 'near neutral, may look pale' } elseif ($v[2] -ge 200 -and $v[2] -lt 340) { 'cool cast' } elseif ($v[2] -ge 340 -or $v[2] -lt 25) { 'pink or red cast' } elseif ($v[2] -gt 80) { 'yellow or green cast' } else { 'natural' }
  [pscustomobject]@{ Photo = $photo; Person = $person; Light = [Math]::Round($v[0], 2); Chroma = [Math]::Round($v[1], 3); Hue = [Math]::Round($v[2]); Note = $note }
}
