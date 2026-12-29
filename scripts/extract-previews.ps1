# Saves the camera's own picture from every photo, without Photoshop. Fast first look, and the truth for clothes and skin colors.
param([Parameter(Mandatory)][string]$Source, [Parameter(Mandatory)][string]$Out, [string[]]$Only, [int]$Max = 1600)
. "$PSScriptRoot\common.ps1"
Import-Tool RawInfo
$Out = New-Folder $Out
foreach ($f in Get-SourcePhoto $Source $Only) {
  $side = [IO.Path]::ChangeExtension($f.FullName, '.jpg')
  $size = [RawInfo]::SavePreview($f.FullName, (Join-Path $Out ($f.BaseName + '.jpg')), $Max)
  if (-not $size -and (Test-Path -LiteralPath $side)) { $size = [RawInfo]::SavePreview($side, (Join-Path $Out ($f.BaseName + '.jpg')), $Max) }
  "$($f.BaseName): $(if ($size) { $size } else { 'no camera picture inside, use a neutral render' })"
}
