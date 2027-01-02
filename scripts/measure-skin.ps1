# Reports skin color per person, for comparing people and photos with each other. It is not a target to force.
# -Regions: 'PHOTO:Person:left,top,right,bottom' as fractions of the picture. Pick lit skin only, without hair or background.
# -Before adds the change against the original: folder with the same photos in the same crop, for example neutral renders beside uncropped edits.
# A region on teeth or the white of an eye shows whether the skin correction reached them: their Chroma should not rise.
param([Parameter(Mandatory)][string]$Folder, [Parameter(Mandatory)][string[]]$Regions, [string]$Before)
. "$PSScriptRoot\common.ps1"
Import-Tool LutTools; $Regions = Expand-List $Regions ';'
function Get-Frame([string]$file) {
  # Crop and level from the record render.ps1 keeps beside its pictures. $null = no record.
  $d = Join-Path (Split-Path $file -Parent) "raw\$([IO.Path]::GetFileNameWithoutExtension($file)).done"; if (-not (Test-Path -LiteralPath $d)) { return $null }
  $own = @([IO.File]::ReadAllText($d).Split("`n"))[2]; $v = if ($own) { ConvertFrom-Json $own }
  $crop = if ($v.crop) { @($v.crop | ForEach-Object { ([double]$_).ToString($Inv) }) -join ',' } else { '0,0,1,1' }; $level = [double](Get-Value $v 'level' 0)
  # keep can reduce the level, so it belongs to the frame too.
  "$crop level $($level.ToString($Inv))$(if ($level -and $v.keep) { " keep $(ConvertTo-Json $v.keep -Depth 5 -Compress)" })"
}
function Get-Shape([string]$file) { $im = Open-Upright $file; try { $im.Width / $im.Height } finally { $im.Dispose() } }
foreach ($r in $Regions) {
  $photo, $person, $box = Split-Region $r 3; $p = Find-Picture $Folder $photo; if (-not $p) { throw "$photo is not in $Folder" }
  $v = [LutTools]::Skin($p, (ConvertTo-Box $box))
  # Natural skin of every depth sits near hue 30-75. Hue 200-340 means blue, violet or magenta light dominates.
  $note = if ($v[1] -lt 0.02) { 'near neutral, may look pale' } elseif ($v[2] -ge 200 -and $v[2] -lt 340) { 'cool cast' } elseif ($v[2] -ge 340 -or $v[2] -lt 25) { 'pink or red cast' } elseif ($v[2] -gt 80) { 'yellow or green cast' } else { 'natural' }
  $row = [ordered]@{ Photo = $photo; Person = $person; Light = [Math]::Round($v[0], 2); Chroma = [Math]::Round($v[1], 3); Hue = [Math]::Round($v[2]) }
  if ($Before) {
    $q = Find-Picture $Before $photo; if (-not $q) { throw "$photo is not in $Before" }
    if ([Math]::Abs((Get-Shape $p) / (Get-Shape $q) - 1) -gt 0.01) { throw "${photo}: the two pictures have different crops, so the region would show different places. Compare pictures with the same crop." }
    $new = Get-Frame $p; $was = Get-Frame $q; if (-not $was) { $was = '0,0,1,1 level 0' }
    if ($new -and $new -ne $was) { throw "${photo}: crop or level differ ($new / $was), so the region would show different places. Render the edit without crop and level, or -Before with the same ones." }
    if (-not $new) { Write-Warning "${photo}: no record of its crop and level here. The change is only right if both pictures show exactly the same frame. Use the folder render.ps1 wrote to." }
    $o = [LutTools]::Skin($q, (ConvertTo-Box $box)); $turn = $v[2] - $o[2]; if ($turn -gt 180) { $turn -= 360 } elseif ($turn -lt -180) { $turn += 360 }
    $row.LightChange = [Math]::Round($v[0] - $o[0], 2); $row.ChromaChange = [Math]::Round($v[1] - $o[1], 3)
    # Hue means nothing for a color that is almost gray.
    $row.HueChange = if ($v[1] -lt 0.02 -or $o[1] -lt 0.02) { $null } else { [Math]::Round($turn) }
  }
  $row.Note = $note; [pscustomobject]$row
}
