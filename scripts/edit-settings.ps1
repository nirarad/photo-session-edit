# Applies a table of changes to a settings file, so nobody rewrites JSON by hand. Everything that is not in the table stays as it is.
# -Changes: CSV with the columns Photo, Mask, Setting, Action, Value. Photo "base" = the shared settings. Mask empty = the whole photo. Action: add or set.
# All rows are checked first. One wrong row, and nothing is written.
param([Parameter(Mandatory)][string]$Settings, [Parameter(Mandatory)][string]$Changes, [Parameter(Mandatory)][string]$Out, [string]$Source)   # -Source: photo folder, to check the names
. "$PSScriptRoot\common.ps1"
$cfg = Read-Json $Settings
if (-not $cfg -or -not ($cfg.PSObject.Properties['base'] -or $cfg.PSObject.Properties['photos'])) { throw "No settings in ${Settings}: it needs 'base' or 'photos'." }
$table = @(Import-Csv -LiteralPath $Changes -Encoding UTF8); if (-not $table) { throw "No changes in $Changes" }
$lack = @('Photo', 'Setting', 'Action', 'Value' | Where-Object { $table[0].PSObject.Properties.Name -notcontains $_ }); if ($lack) { throw "Columns missing in ${Changes}: $($lack -join ', ')" }
$known = if ($Source) { @(Get-SourcePhoto $Source | ForEach-Object BaseName) }
function Set-Member($object, [string]$name, $value) { if ($object.PSObject.Properties[$name]) { $object.$name = $value } else { $object | Add-Member NoteProperty $name $value } }
foreach ($k in 'base', 'photos') { if ($null -eq $cfg.$k) { Set-Member $cfg $k (New-Object PSObject) } }
$faults = @(); $touched = @(); $line = 1
foreach ($r in $table) {
  $line++; $where = "line $line, $($r.Photo)$(if ($r.Mask) { ", mask '$($r.Mask)'" }), $($r.Setting)"; $value = 0.0
  try {
    if (-not [double]::TryParse($r.Value, [Globalization.NumberStyles]::Float, $Inv, [ref]$value)) { throw "'$($r.Value)' is not a number" }
    if ($r.Action -notin 'add', 'set') { throw "Action must be add or set, not '$($r.Action)'" }
    if (-not $r.Photo) { throw 'no photo' }
    if ($r.Photo -eq 'base') { $target = $cfg.base } else {
      if ($known -and $known -notcontains $r.Photo) { throw 'no such photo' }
      if (-not $cfg.photos.PSObject.Properties[$r.Photo]) { if ($r.Mask) { throw 'this photo has no masks' }; if (-not $known) { throw 'not in the settings. Pass -Source to add photos' }; Set-Member $cfg.photos $r.Photo (New-Object PSObject) }
      $target = $cfg.photos.($r.Photo)
    }
    $own = @('lutStrength'); $names = $GlobalNames
    if ($r.Mask) {
      if ($r.Photo -eq 'base') { throw 'masks belong to a photo' }
      $target = @($target.masks | Where-Object { $_.name -eq $r.Mask }); if ($target.Count -ne 1) { throw "$($target.Count) masks have this name" }; $target = $target[0]; $own = @('amount'); $names = $LocalNames
    }
    if ($own -cnotcontains $r.Setting -and -not (Test-SettingName $r.Setting $names)) { throw 'unknown setting. Write it exactly as in references/settings.md' }
    $now = $target.($r.Setting)
    if ($r.Action -eq 'add') {
      # A photo's own value replaces the shared one, so a first change has to start from the shared value.
      if ($null -eq $now -and -not $r.Mask -and $r.Photo -ne 'base') { $now = $cfg.base.($r.Setting) }
      if ($null -eq $now) { if ($r.Setting -cin 'Temperature', 'Tint' -and -not $r.Mask) { throw 'the as-shot value is not in the settings. Use set' }; $now = if ($r.Setting -cin 'amount', 'lutStrength') { 1 } else { 0 } }
      $value = [Math]::Round([double]$now + $value, 4)
    }
    $low, $high = if ($r.Setting -cin 'amount', 'lutStrength') { 0, 1 } elseif ($r.Setting -ceq 'Exposure2012') { $(if ($r.Mask) { -4, 4 } else { -5, 5 }) } elseif ($r.Setting -cmatch '2012$|^(Texture|Dehaze|Vibrance|Saturation|IncrementalT.*|(Hue|Saturation|Luminance)Adjustment.*)$' -or $r.Mask) { -100, 100 } else { -1e9, 1e9 }
    if ($value -lt $low -or $value -gt $high) { throw "$value is outside $low to $high" }
    Set-Member $target $r.Setting $(if ($value -eq [Math]::Round($value)) { [int]$value } else { $value }); $touched += $r.Photo
  } catch { $faults += "${where}: $($_.Exception.Message)" }
}
if ($faults) { throw "Nothing was written.`n$($faults -join "`n")" }
# Write beside the target and read it back first, so a failure never leaves an empty file.
New-Parent $Out; $Out = [IO.Path]::GetFullPath($Out); $temp = "$Out.new"; $json = ConvertTo-Json $cfg -Depth 20
[IO.File]::WriteAllText($temp, $json, (New-Object Text.UTF8Encoding $false))
if ((ConvertTo-Json (Read-Json $temp) -Depth 20) -cne $json) { Remove-Item -LiteralPath $temp; throw 'The new settings could not be read back. The old file is unchanged.' }
Move-Item -LiteralPath $temp $Out -Force
"$($table.Count) changes in $(@($touched | Select-Object -Unique).Count) photos: $Out"
