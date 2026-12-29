# Proves that a protected area did not change. White in the mask = protected. Without a mask, compares the whole picture.
# A new JPEG save alone gives an average below 1 and only a few larger differences.
param([Parameter(Mandatory)][string]$Before, [Parameter(Mandatory)][string]$After, [string]$Mask, [switch]$OutsideMask, [int]$Limit = 10)
. "$PSScriptRoot\common.ps1"
Import-Tool CheckTools
if (-not $Mask) { $Mask = [NullString]::Value } else { $Mask = (Resolve-Path -LiteralPath $Mask).ProviderPath }
$d = [CheckTools]::Difference((Resolve-Path -LiteralPath $Before).ProviderPath, (Resolve-Path -LiteralPath $After).ProviderPath, $(if ($Mask) { $Mask } else { [NullString]::Value }), (-not $OutsideMask), $Limit)
$ok = $d[0] -lt 1.5 -and $d[2] -lt 0.05
"$(if ($ok) { 'UNCHANGED' } else { 'CHANGED' }): average difference $([Math]::Round($d[0], 2)), largest $($d[1]), over $Limit in $([Math]::Round($d[2], 3))% of the area (0-255 scale)"
