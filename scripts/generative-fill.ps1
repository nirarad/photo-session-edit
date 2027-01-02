# Adobe Generative Fill: extends the canvas or fills an area with invented content. ONLY when the user asked for it for this photo.
# The photo is sent to Adobe's servers and uses the user's generative credits. Needs a signed-in Photoshop 2024 or newer.
param(
  [Parameter(Mandatory)][string]$Image,
  [Parameter(Mandatory)][string]$Out,                # new .jpg. A layered .psd is saved beside it
  [string]$Extend,                                    # "left,top,right,bottom": new canvas per side, as fractions of the width or height
  [string]$Area,                                      # 'x,y x,y x,y ...': area to fill, as fractions of the photo
  [string]$Prompt = '',                               # empty = continue the surroundings
  [Parameter(Mandatory)][switch]$UserAskedForThis,
  [string]$Photoshop
)
. "$PSScriptRoot\photoshop.ps1"
if (-not $UserAskedForThis) { throw 'Only use this when the user asked for generative content in this photo.' }
if ([bool]$Extend -eq [bool]$Area) { throw 'Pass either -Extend or -Area.' }
$Image = (Resolve-Path -LiteralPath $Image).ProviderPath; $Out = [IO.Path]::GetFullPath($Out)
if ($Image -eq $Out) { throw 'Save to a new file, so the real photo stays.' }
$im = [Drawing.Image]::FromFile($Image); $w = $im.Width; $h = $im.Height; $im.Dispose(); $o = 8   # overlap in pixels, hides the seam
if ($Extend) {
  $e = [double[]]($Extend.Split(',') | ForEach-Object { [double]::Parse($_, $Inv) }); if ($e.Count -ne 4 -or ($e | Where-Object { $_ -lt 0 -or $_ -gt 1 }) -or -not ($e | Where-Object { $_ -gt 0 })) { throw 'Extend needs four fractions from 0 to 1, for example "0,0,0.2,0".' }
  $l = [int]($e[0] * $w); $t = [int]($e[1] * $h); $r = [int]($e[2] * $w); $b = [int]($e[3] * $h); $nw = $w + $l + $r; $nh = $h + $t + $b
  $x0 = if ($l) { $l + $o } else { 0 }; $y0 = if ($t) { $t + $o } else { 0 }; $x1 = if ($r) { $l + $w - $o } else { $nw }; $y1 = if ($b) { $t + $h - $o } else { $nh }
  $select = "d.resizeCanvas(UnitValue($($w + $l), 'px'), UnitValue($($h + $t), 'px'), AnchorPosition.BOTTOMRIGHT); d.resizeCanvas(UnitValue($nw, 'px'), UnitValue($nh, 'px'), AnchorPosition.TOPLEFT);
d.selection.selectAll(); d.selection.select([[$x0,$y0],[$x1,$y0],[$x1,$y1],[$x0,$y1]], SelectionType.DIMINISH);"
} else {
  $p = @($Area -split '[ ,]+' | Where-Object { $_ } | ForEach-Object { [double]::Parse($_, $Inv) }); if ($p.Count -lt 6 -or $p.Count % 2) { throw 'Area needs three or more x,y points.' }
  $pts = for ($i = 0; $i -lt $p.Count; $i += 2) { "[$([int]($p[$i] * $w)),$([int]($p[$i + 1] * $h))]" }; $select = "d.selection.select([$($pts -join ',')]);"
}
$app = Connect-Photoshop $Photoshop
try {
Invoke-Photoshop $app @"
var d = openNew($(ConvertTo-JsPath $Image));
try {
  $select
  var s = stringIDToTypeID, a = new ActionDescriptor(), r = new ActionReference(), text = $(ConvertTo-Json $Prompt);
  r.putEnumerated(charIDToTypeID('Dcmn'), charIDToTypeID('Ordn'), charIDToTypeID('Trgt')); a.putReference(charIDToTypeID('null'), r);
  a.putString(s('prompt'), text); a.putString(s('serviceID'), 'clio'); a.putEnumerated(s('mode'), s('syntheticFillMode'), s('inpaint'));
  var o = new ActionDescriptor(), c = new ActionDescriptor();
  c.putString(s('gi_PROMPT'), text); c.putString(s('gi_MODE'), 'tinp'); c.putInteger(s('gi_SEED'), -1); c.putInteger(s('gi_NUM_STEPS'), -1); c.putInteger(s('gi_GUIDANCE'), 6); c.putInteger(s('gi_SIMILARITY'), 0);
  c.putBoolean(s('gi_CROP'), false); c.putBoolean(s('gi_DILATE'), false); c.putInteger(s('gi_CONTENT_PRESERVE'), 0); c.putBoolean(s('gi_ENABLE_PROMPT_FILTER'), true);
  o.putObject(s('clio'), s('clio'), c); a.putObject(s('serviceOptionsList'), s('target'), o);
  executeAction(s('syntheticFill'), a, DialogModes.NO);
  var p = new PhotoshopSaveOptions(); p.layers = true; d.saveAs(new File($(ConvertTo-JsPath ([IO.Path]::ChangeExtension($Out, '.psd')))), p, true);
  saveJpeg(d, $(ConvertTo-JsPath $Out), 12); result = 'OK ' + d.width.as('px') + 'x' + d.height.as('px');
} finally { d.close(SaveOptions.DONOTSAVECHANGES); }
"@
} finally { Unlock-Photoshop }
$Out
