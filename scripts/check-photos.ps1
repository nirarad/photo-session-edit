# Measures every edited photo and names the ones that need a closer look. Costs no AI tokens, so run it on the whole set.
# Dark or bright by intention is fine. The flags say where to look, not what is wrong.
param([Parameter(Mandatory)][string]$Edits, [string]$Before, [string[]]$Only, [switch]$All)
. "$PSScriptRoot\common.ps1"
Import-Tool CheckTools
$rows = foreach ($f in Get-Picture $Edits $Only) {
  $s = [CheckTools]::Stats($f.FullName); $o = $null
  if ($Before) { $p = Find-Picture $Before $f.BaseName; if ($p) { $o = [CheckTools]::Stats($p) } }
  [pscustomobject]@{ Photo = $f.BaseName; Light = $s[0]; Contrast = $s[1]; Color = $s[2]; Blown = $s[3]; Black = $s[4]; Warmth = $s[5]; Old = $o; Look = '' }
}
$rows = @($rows); if (-not $rows) { throw 'No pictures found.' }
function Get-Median($v) { $v = @($v | Sort-Object); $v[[Math]::Floor($v.Count / 2)] }
$mid = @{}; $dev = @{}
foreach ($k in 'Light', 'Contrast', 'Color', 'Warmth') { $mid[$k] = Get-Median $rows.$k; $dev[$k] = [Math]::Max(3, 1.5 * (Get-Median ($rows.$k | ForEach-Object { [Math]::Abs($_ - $mid[$k]) }))) }
# Change of each photo against its earlier version, compared with the change the whole set got.
$shift = @{ Contrast = 1; Color = 1 }; $withOld = @($rows | Where-Object Old)
if ($withOld) { $shift.Contrast = Get-Median ($withOld | ForEach-Object { ($_.Contrast + 2) / ($_.Old[1] + 2) }); $shift.Color = Get-Median ($withOld | ForEach-Object { ($_.Color + 2) / ($_.Old[2] + 2) }) }
foreach ($r in $rows) {
  $why = @()
  if ($rows.Count -ge 5) { foreach ($k in $mid.Keys) { $d = $r.$k - $mid[$k]; if ([Math]::Abs($d) -gt 2.5 * $dev[$k]) { $why += "$($k.ToLower()) far $(if ($d -gt 0) { 'above' } else { 'below' }) the set" } } }
  if ($r.Blown -gt $(if ($r.Old) { $r.Old[3] + 0.5 } else { 2 })) { $why += 'blown highlights' }
  if ($r.Black -gt $(if ($r.Old) { $r.Old[4] + 8 } else { 25 })) { $why += 'crushed blacks' }
  if ($r.Old) {
    foreach ($m in @(@('Contrast', 1, 'contrast'), @('Color', 2, 'color'))) {
      $x = ($r.($m[0]) + 2) / ($r.Old[$m[1]] + 2) / $shift[$m[0]]
      if ($x -gt 1.4) { $why += "$($m[2]) raised more than in the other photos" } elseif ($x -lt 0.7) { $why += "$($m[2]) lowered more than in the other photos" }
    }
  }
  $r.Look = $why -join ', '
}
"$($rows.Count) photos measured, $(@($rows | Where-Object Look).Count) to look at closely"
if ($withOld) { "The whole set against before: contrast x$([Math]::Round($shift.Contrast, 2)), color x$([Math]::Round($shift.Color, 2))" }
$rows | Where-Object { $All -or $_.Look } | ForEach-Object { [pscustomobject]@{ Photo = $_.Photo; Light = [Math]::Round($_.Light); Contrast = [Math]::Round($_.Contrast); Color = [Math]::Round($_.Color); 'Blown%' = [Math]::Round($_.Blown, 1); 'Black%' = [Math]::Round($_.Black, 1); Warmth = [Math]::Round($_.Warmth); 'Look at' = $_.Look } } | Format-Table -AutoSize -Wrap | Out-String -Width 160
