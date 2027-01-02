# Shows whether this computer can run the skill. Starts nothing and changes nothing.
param([string]$Photos, [string]$References)
. "$PSScriptRoot\photoshop.ps1"
"Windows PowerShell: $($PSVersionTable.PSVersion)$(if ($PSVersionTable.PSEdition -eq 'Core') { '  WARNING: use Windows PowerShell 5.1 (powershell.exe), not pwsh' })"
$all = Get-PhotoshopInstall
if ($all) { "Photoshop, in order of preference:"; $all | ForEach-Object { "  $($_.Name)  version $($_.Version)$(if ($_.Running) { '  running' })" } } else { 'MISSING: Photoshop with Camera Raw' }
$temp = Get-PSDrive ([IO.Path]::GetTempPath().Substring(0, 1))
"Free space for temporary files: $([Math]::Round($temp.Free / 1GB)) GB$(if ($temp.Free -lt 10GB) { '  WARNING: 10 GB or more is recommended' })"
if ($Photos) {
  $f = @(Get-SourcePhoto $Photos)
  "Photos: $($f.Count) ($((($f | Group-Object { $_.Extension.ToLower() }) | ForEach-Object { "$($_.Count) $($_.Name)" }) -join ', ')). A full render takes up to about $([Math]::Ceiling($f.Count * 10 / 60)) min."
}
if ($References) { "References: $(@(Get-Picture $References).Count) pictures" }
