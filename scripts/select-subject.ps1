# Finds the main subject (or the sky) with Photoshop's own selection tools.
# Writes <name>.png masks (white = selected), a review sheet, and prints boxes to use for "keep", masks and crops.
param(
  [Parameter(Mandatory)][string]$Images,       # folder with neutral renders (for planning) or finished edits (for effects)
  [Parameter(Mandatory)][string]$Out,
  [string[]]$Only,
  [ValidateSet('Subject', 'Sky')][string]$What = 'Subject',
  [string]$Photoshop
)
. "$PSScriptRoot\photoshop.ps1"
Import-Tool MaskTools
$files = @(Get-Picture (Resolve-Path -LiteralPath $Images).ProviderPath $Only); if (-not $files) { throw 'No pictures found.' }
$Out = New-Folder $Out; $view = New-Folder (Join-Path $Out 'overlay')
$app = Connect-Photoshop $Photoshop
$action = if ($What -eq 'Sky') { 'selectSky' } else { 'autoCutout' }
$done = @()
try {
foreach ($f in $files) {
  $png = Join-Path $Out ($f.BaseName + '.png')
  try {
    [void](Invoke-Photoshop $app @"
var d = openNew($(ConvertTo-JsPath $f.FullName));
try {
  var q = new ActionDescriptor(); q.putBoolean(stringIDToTypeID('sampleAllLayers'), false); executeAction(stringIDToTypeID('$action'), q, DialogModes.NO);
  var found = true; try { d.selection.bounds; } catch (e) { found = false; } if (!found) throw 'nothing found';
  var ch = d.channels.add(); d.selection.store(ch); d.selection.deselect(); d.activeChannels = d.componentChannels; var l = d.artLayers.add(); d.activeLayer = l;
  var k = new SolidColor(), w = new SolidColor(); k.rgb.red = k.rgb.green = k.rgb.blue = 0; w.rgb.red = w.rgb.green = w.rgb.blue = 255;
  d.selection.selectAll(); d.selection.fill(k); d.selection.load(ch); d.selection.fill(w); d.selection.deselect(); ch.remove(); d.flatten();
  d.saveAs(new File($(ConvertTo-JsPath $png)), new PNGSaveOptions(), true, Extension.LOWERCASE);
} finally { d.close(SaveOptions.DONOTSAVECHANGES); }
"@)
    [MaskTools]::Overlay($f.FullName, $png, (Join-Path $view ($f.BaseName + '.jpg')), 900)
    $done += $f.BaseName
    "$($f.BaseName): $(([MaskTools]::Describe($png)) -join "`n    ")"
  } catch { "$($f.BaseName): no $($What.ToLower()) found. $($_.Exception.Message)" }
}
} finally { Unlock-Photoshop }
if ($done) { & "$PSScriptRoot\contact-sheet.ps1" -Folders $view -OutFile (Join-Path $Out 'overlay-sheet.jpg') -Only $done }
