# Copies checked photos from a work folder to the delivery folder. Versions already there are moved to "previous" first, never lost.
param([Parameter(Mandatory)][string]$From, [Parameter(Mandatory)][string]$To, [string[]]$Only, [string]$Settings, [string]$Lut, [string]$Suffix = '', [switch]$AllowSmall, [switch]$Psd)
# -Psd also delivers the layered files made with render.ps1 -Psd. Only when the user asked for them.
. "$PSScriptRoot\common.ps1"
$files = @(Get-Picture $From $Only); if (-not $files) { throw 'Nothing to copy.' }
$small = @($files | Where-Object { $p = Join-Path $From "raw\$($_.BaseName).done"; (Test-Path -LiteralPath $p) -and (Get-Content -LiteralPath $p -Raw) -match 'MaxSize=[1-9]' } | ForEach-Object BaseName)
if ($small -and -not $AllowSmall) { throw "These are small test renders, not finished photos: $($small -join ', '). Render them at full size, or pass -AllowSmall if the user wants small files." }
# A render without some of its masks is a test, not the finished edit.
$partial = @($files | Where-Object { $p = Join-Path $From "raw\$($_.BaseName).done"; (Test-Path -LiteralPath $p) -and "$(Get-Content -LiteralPath $p -TotalCount 1)" -match ' NoMasks=True| SkipMask=' } | ForEach-Object BaseName)
if ($partial) { throw "Rendered with -NoMasks or -SkipMask, so masks are missing: $($partial -join ', '). Deliver the full render." }
$layered = @()
if ($Psd) {
  # A PSD from an earlier render would not match the photo, so the render's own record decides.
  $layered = @($files | ForEach-Object { @{ From = Join-Path $From ($_.BaseName + '.psd'); Name = $_.BaseName + $Suffix + '.psd'; Photo = $_.BaseName } })
  $none = @($layered | Where-Object { $d = Join-Path $From "raw\$($_.Photo).done"; -not ((Test-Path -LiteralPath $_.From) -and (Test-Path -LiteralPath $d) -and (Get-Content -LiteralPath $d -TotalCount 1) -match ' Psd=True') } | ForEach-Object { $_.Photo })
  if ($none) { throw "No PSD that matches the finished photo: $($none -join ', '). Render them again with -Psd." }
}
$To = New-Folder $To; $listFile = Join-Path $To 'previous\delivered-files.txt'
if (Get-ChildItem -LiteralPath $To -File | Where-Object { $RawExtensions -contains $_.Extension.ToLower() }) { throw "$To holds RAW originals. Choose another folder, for example a new subfolder." }
$known = @(if (Test-Path -LiteralPath $listFile) { [IO.File]::ReadAllLines($listFile) })
$foreign = @(@($files | ForEach-Object { $_.BaseName + $Suffix + $_.Extension }) + @($layered | ForEach-Object { $_.Name }) | Where-Object { (Test-Path -LiteralPath (Join-Path $To $_)) -and $known -notcontains $_ })
if ($foreign) { throw "Not replaced, because these files were not made by this skill and may be originals: $($foreign -join ', '). Choose another folder." }
$old = Join-Path $To ('previous\' + (Get-Date).ToString('yyyy-MM-dd_HHmmss')); $moved = 0; $failed = @(); $stale = @()
function Copy-Checked([string]$a, [string]$b) {
  # A photo that is open in a viewer can refuse to be replaced for a moment.
  for ($i = 1; $i -le 8; $i++) {
    try { Copy-Item -LiteralPath $a $b -Force; if ((Get-FileHash -LiteralPath $a).Hash -eq (Get-FileHash -LiteralPath $b).Hash) { return $true } } catch { }
    Start-Sleep -Seconds 1
  }
  $false
}
$extra = @(@($Settings, $Lut) | Where-Object { $_ } | ForEach-Object { Get-Item -LiteralPath $_ })
$jobs = @($files | ForEach-Object { @{ From = $_.FullName; Name = $_.BaseName + $Suffix + $_.Extension; Photo = $_.BaseName } }) + $layered + @($extra | ForEach-Object { @{ From = $_.FullName; Name = $_.Name } })
foreach ($j in $jobs) {
  $dst = Join-Path $To $j.Name; $layers = if ($j.Photo -and -not $Psd) { $j.Photo + $Suffix + '.psd' }
  if (Test-Path -LiteralPath $dst) {
    if ((Get-FileHash -LiteralPath $dst).Hash -eq (Get-FileHash -LiteralPath $j.From).Hash) { continue }
    # The photo changes, so a PSD this skill delivered with the earlier version no longer matches. It goes first: if it is open, both stay as they were.
    if ($layers -and $known -contains $layers -and (Test-Path -LiteralPath (Join-Path $To $layers))) {
      [void](New-Folder $old); $gone = Copy-Checked (Join-Path $To $layers) (Join-Path $old $layers)
      if ($gone) { try { Remove-Item -LiteralPath (Join-Path $To $layers) -Force } catch { $gone = $false } }
      if (-not $gone) { $failed += $layers, $j.Name; continue }
      $known = @($known | Where-Object { $_ -ne $layers }); $stale += $layers; $moved++
    }
    [void](New-Folder $old); if (-not (Copy-Checked $dst (Join-Path $old $j.Name))) { $failed += $j.Name; continue }; $moved++
  }
  if (Copy-Checked $j.From $dst) { $known += $j.Name } else { $failed += $j.Name }
}
[void](New-Folder (Join-Path $To 'previous')); [IO.File]::WriteAllLines($listFile, [string[]]@($known | Sort-Object -Unique))
"$(@($files | Where-Object { $failed -notcontains ($_.BaseName + $Suffix + $_.Extension) }).Count) of $($files.Count) photos are in $To$(if ($Psd) { ', with PSD files' })$(if ($moved) { ". $moved earlier versions kept in $old" })"
if ($stale) { "Moved away with the earlier version, because they no longer match: $($stale -join ', '). If the user still wants PSD files, render with -Psd and publish with -Psd." }
if ($failed) { throw "Not replaced, probably open in another program: $($failed -join ', '). Close them and run this again." }
