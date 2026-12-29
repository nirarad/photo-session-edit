# Corrects a mask by hand. Shapes are 'x,y x,y x,y ...' as fractions of the picture, three points or more.
# Example: edit-mask.ps1 -Mask m.png -Out m2.png -Add '0.1,0.5 0.2,0.5 0.2,0.7' -Photo photo.jpg -View check.jpg
param([Parameter(Mandatory)][string]$Mask, [Parameter(Mandatory)][string]$Out, [string[]]$Add, [string[]]$Remove, [string]$Photo, [string]$View)
. "$PSScriptRoot\common.ps1"
Import-Tool MaskTools
function ConvertTo-Shapes($list) {
  $list = @($list | Where-Object { $_ }); $o = New-Object 'double[][]' $list.Count
  for ($i = 0; $i -lt $list.Count; $i++) { $o[$i] = [double[]]($list[$i] -split '[ ,]+' | Where-Object { $_ } | ForEach-Object { [double]::Parse($_, $Inv) }); if ($o[$i].Count -lt 6 -or $o[$i].Count % 2) { throw "Need three or more x,y points: $($list[$i])" } }
  , $o
}
if ([IO.Path]::GetFullPath($Mask) -eq [IO.Path]::GetFullPath($Out)) { throw 'Write the corrected mask to a new file.' }
[MaskTools]::Paint((Resolve-Path -LiteralPath $Mask).ProviderPath, [IO.Path]::GetFullPath($Out), (ConvertTo-Shapes $Add), (ConvertTo-Shapes $Remove))
if ($Photo -and $View) { [MaskTools]::Overlay((Resolve-Path -LiteralPath $Photo).ProviderPath, [IO.Path]::GetFullPath($Out), [IO.Path]::GetFullPath($View), 1500) }
$Out
