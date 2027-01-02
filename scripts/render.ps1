# Renders photos through Adobe Camera Raw with settings from a JSON file. See references/settings.md.
# Originals are only read. Each one is copied to <Out>\raw with its settings, then saved as a JPEG in <Out>.
param(
  [Parameter(Mandatory)][string]$Source,
  [Parameter(Mandatory)][string]$Settings,
  [Parameter(Mandatory)][string]$Out,
  [string[]]$Only,
  [string]$Lut,
  [string]$Neutral,          # folder with neutral full-frame renders. Saves one extra opening per cropped photo.
  [switch]$NoMasks,          # for the halo check: the same render without local masks
  [string[]]$SkipMask,       # leave out only the masks with these names, to see what each one does
  [switch]$Psd,              # ONLY when the user asked for it: also save a layered 16-bit PSD beside each JPEG
  [int]$MaxSize = 0,         # longest side in pixels for fast tests. 0 = full size
  [switch]$Resume,           # skip photos already rendered with exactly the same settings, LUT and size
  [string]$Photoshop,        # part of a version name, for example "2025". Default: the newest installed
  [ValidateRange(0,12)][int]$Quality = 12
)
. "$PSScriptRoot\photoshop.ps1"
Import-Tool RawInfo
$Source = (Resolve-Path -LiteralPath $Source).ProviderPath
$Out = New-Folder $Out
if ($Out.TrimEnd('\') -eq $Source.TrimEnd('\')) { throw 'Out must not be the folder with the originals.' }
$rawDir = New-Folder (Join-Path $Out 'raw')
if ($Lut) { $Lut = (Resolve-Path -LiteralPath $Lut).ProviderPath; Import-Tool LutTools }
$cfg = Read-Json $Settings
# Without this check an empty or wrong file would render every photo unedited and look like a success.
if (-not $cfg -or -not ($cfg.PSObject.Properties['base'] -or $cfg.PSObject.Properties['photos'])) { throw "No settings in ${Settings}: it needs 'base' or 'photos'. For a neutral render use {""base"":{}}." }
$files = @(Get-SourcePhoto $Source $Only)
if ($cfg.photos) {
  $known = @(Get-SourcePhoto $Source | ForEach-Object BaseName)
  $cfg.photos.PSObject.Properties | Where-Object { $known -notcontains $_.Name } | ForEach-Object { Write-Warning "Settings for '$($_.Name)' match no photo." }
}
$lutHash = if ($Lut) { (Get-FileHash -LiteralPath $Lut).Hash } else { 'none' }
$SkipMask = @(Expand-List $SkipMask)
function Get-Stamp($f) {
  # Everything that decides how the finished file looks. Compared by -Resume, and MaxSize also by publish.ps1.
  $own = if ($cfg.photos) { $cfg.photos.PSObject.Properties[$f.BaseName] }
  "MaxSize=$MaxSize Quality=$Quality NoMasks=$([bool]$NoMasks) Lut=$lutHash File=$($f.Length)$(if ($SkipMask) { " SkipMask=$($SkipMask -join ',')" })$(if ($Psd) { ' Psd=True' })`n$(ConvertTo-Json $cfg.base -Depth 9 -Compress)`n$(if ($own) { ConvertTo-Json $own.Value -Depth 9 -Compress })"
}
if ($Resume) {
  $files = @($files | Where-Object { $d = Join-Path $rawDir ($_.BaseName + '.done'); -not ((Test-Path -LiteralPath (Join-Path $Out ($_.BaseName + '.jpg'))) -and (Test-Path -LiteralPath $d) -and [IO.File]::ReadAllText($d) -ceq (Get-Stamp $_) -and (-not $Psd -or (Test-Path -LiteralPath (Join-Path $Out ($_.BaseName + '.psd'))))) })
  if (-not $files) { 'Everything is already rendered.'; return }
}

# Camera Raw ignores names it does not know, so check them here.
$colors = '(Red|Orange|Yellow|Green|Aqua|Blue|Purple|Magenta)'
$globalNames = 'Exposure2012 Contrast2012 Highlights2012 Shadows2012 Whites2012 Blacks2012 Clarity2012 Texture Dehaze Vibrance Saturation WhiteBalance Temperature Tint IncrementalTemperature IncrementalTint Sharpness SharpenRadius SharpenDetail SharpenEdgeMasking LuminanceSmoothing LuminanceNoiseReductionDetail LuminanceNoiseReductionContrast ColorNoiseReduction ColorNoiseReductionDetail ColorNoiseReductionSmoothness ToneCurveName2012 ToneCurvePV2012 ToneCurvePV2012Red ToneCurvePV2012Green ToneCurvePV2012Blue ParametricShadows ParametricDarks ParametricLights ParametricHighlights ParametricShadowSplit ParametricMidtoneSplit ParametricHighlightSplit SplitToningShadowHue SplitToningShadowSaturation SplitToningHighlightHue SplitToningHighlightSaturation SplitToningBalance ColorGradeMidtoneHue ColorGradeMidtoneSat ColorGradeShadowLum ColorGradeMidtoneLum ColorGradeHighlightLum ColorGradeBlending ColorGradeGlobalHue ColorGradeGlobalSat ColorGradeGlobalLum LensProfileEnable LensProfileSetup AutoLateralCA LensManualDistortionAmount VignetteAmount VignetteMidpoint DefringePurpleAmount DefringePurpleHueLo DefringePurpleHueHi DefringeGreenAmount DefringeGreenHueLo DefringeGreenHueHi PerspectiveUpright PerspectiveVertical PerspectiveHorizontal PerspectiveRotate PerspectiveAspect PerspectiveScale PerspectiveX PerspectiveY PostCropVignetteAmount PostCropVignetteMidpoint PostCropVignetteFeather PostCropVignetteRoundness PostCropVignetteStyle PostCropVignetteHighlightContrast GrainAmount GrainSize GrainFrequency CameraProfile ConvertToGrayscale ShadowTint RedHue RedSaturation GreenHue GreenSaturation BlueHue BlueSaturation ProcessVersion Version'.Split(' ')
$localNames = 'Exposure2012 Contrast2012 Highlights2012 Shadows2012 Whites2012 Blacks2012 Clarity2012 Dehaze Texture Saturation Temperature Tint Sharpness LuminanceNoise Moire Defringe'.Split(' ')
function Test-Names($object, [string[]]$names, [string[]]$own, [string]$where) {
  foreach ($p in @($object.PSObject.Properties | ForEach-Object Name)) {
    $family = $p -cmatch "^(Hue|Saturation|Luminance)Adjustment$colors`$|^GrayMixer$colors`$"
    if ($names -ccontains $p -or $own -ccontains $p -or ($family -and $names -ccontains 'Vibrance')) { continue }
    $guess = @($names + $own | Where-Object { $_ -eq $p -or $_ -eq "${p}2012" })[0]
    if ($guess) { throw "${where}: '$p' should be '$guess'." }
    Write-Warning "${where}: '$p' is not a known setting. Camera Raw probably ignores it."
  }
}
function Test-Fraction($object, [string]$name, [string]$where) {
  if ($null -eq $object -or $null -eq $object.$name) { return }
  $v = $object.$name; if ($v -is [string] -or $v -is [array] -or $v -is [bool] -or [double]$v -lt 0 -or [double]$v -gt 1) { throw "${where}: $name must be a number from 0 to 1." }
}
if ($cfg.base) { Test-Names $cfg.base $globalNames @('lutStrength', 'note') 'base'; Test-Fraction $cfg.base 'lutStrength' 'base' }
$maskNames = @()
foreach ($f in $files) {
  $own = if ($cfg.photos) { $cfg.photos.PSObject.Properties[$f.BaseName] }; if (-not $own) { continue }
  Test-Names $own.Value $globalNames @('crop', 'level', 'keep', 'masks', 'lutStrength', 'note') $f.BaseName; Test-Fraction $own.Value 'lutStrength' $f.BaseName
  foreach ($m in $own.Value.masks) { $maskNames += [string]$m.name; Test-Fraction $m 'amount' "$($f.BaseName), mask '$($m.name)'"; Test-Names $m $localNames @('name', 'type', 'amount', 'cx', 'cy', 'rx', 'ry', 'feather', 'from', 'to', 'lumMin', 'lumMax', 'lumFeather', 'note') "$($f.BaseName), mask '$($m.name)'" }
}
$unknown = @($SkipMask | Where-Object { $maskNames -notcontains $_ }); if ($unknown) { throw "No mask has this name in the chosen photos: $($unknown -join ', ')" }
$n6 = { param($q) ([double]$q).ToString('0.######', $Inv) }

function Convert-Point([double]$x, [double]$y, [int]$orientation) {
  # From the upright photo to the unrotated picture, which is how Camera Raw stores positions.
  switch ($orientation) {
    1 { $x, $y } 3 { (1 - $x), (1 - $y) } 6 { $y, (1 - $x) } 8 { (1 - $y), $x }
    default { throw "Orientation $orientation is not supported." }
  }
}

function New-Masks($masks, $orientation) {
  $n = 0; $items = ''
  foreach ($m in $masks) {
    $n++; $loc = ''; $amount = [double](Get-Value $m 'amount' 1)
    foreach ($p in $m.PSObject.Properties) {
      if ($p.Name -cmatch '^[A-Z]') {
        # Slider units in the JSON. Camera Raw stores local exposure as EV/4 and the others as value/100.
        $d = if ($p.Name -eq 'Exposure2012') { 4 } else { 100 }
        $loc += " crs:Local$($p.Name)=`"$(& $n6 ([double]$p.Value * $amount / $d))`""
      }
    }
    if (-not $loc) { throw "Mask '$($m.name)' changes nothing." }
    $id = { [guid]::NewGuid().ToString('N').ToUpper() }
    $common = "crs:MaskActive=`"true`" crs:MaskBlendMode=`"0`" crs:MaskInverted=`"false`" crs:MaskSyncID=`"$(& $id)`" crs:MaskValue=`"1`""
    if ($m.type -eq 'linear') {
      $full = Convert-Point $m.from[0] $m.from[1] $orientation; $zero = Convert-Point $m.to[0] $m.to[1] $orientation
      $shape = "<rdf:li crs:What=`"Mask/Gradient`" crs:MaskName=`"Linear Gradient $n`" $common crs:ZeroX=`"$(& $n6 $zero[0])`" crs:ZeroY=`"$(& $n6 $zero[1])`" crs:FullX=`"$(& $n6 $full[0])`" crs:FullY=`"$(& $n6 $full[1])`"/>"
    } else {
      $u, $v = Convert-Point $m.cx $m.cy $orientation
      $ru, $rv = if ($orientation -ge 5) { [double]$m.ry, [double]$m.rx } else { [double]$m.rx, [double]$m.ry }
      $shape = "<rdf:li crs:What=`"Mask/CircularGradient`" crs:MaskName=`"Radial Gradient $n`" $common crs:Top=`"$(& $n6 ($v - $rv))`" crs:Left=`"$(& $n6 ($u - $ru))`" crs:Bottom=`"$(& $n6 ($v + $rv))`" crs:Right=`"$(& $n6 ($u + $ru))`" crs:Angle=`"0`" crs:Midpoint=`"50`" crs:Roundness=`"0`" crs:Feather=`"$(Get-Value $m 'feather' 70)`" crs:Flipped=`"true`" crs:Version=`"2`"/>"
    }
    $range = ''
    if ($null -ne $m.lumMin -or $null -ne $m.lumMax) {
      # Luminance range multiplied with the shape: only tones between lumMin and lumMax (0..1) change.
      $range = "<rdf:li><rdf:Description crs:What=`"Mask/RangeMask`" crs:MaskActive=`"true`" crs:MaskName=`"Luminance Range $n`" crs:MaskBlendMode=`"1`" crs:MaskInverted=`"true`" crs:MaskSyncID=`"$(& $id)`" crs:MaskValue=`"1`"><crs:CorrectionRangeMask crs:Version=`"+2`" crs:Type=`"2`" crs:Invert=`"false`" crs:SampleType=`"0`" crs:LumMin=`"$(& $n6 (Get-Value $m 'lumMin' 0))`" crs:LumMax=`"$(& $n6 (Get-Value $m 'lumMax' 1))`" crs:LumFeather=`"$(& $n6 (Get-Value $m 'lumFeather' 0.1))`"/></rdf:Description></rdf:li>"
    }
    $items += "<rdf:li><rdf:Description crs:What=`"Correction`" crs:CorrectionAmount=`"1`" crs:CorrectionActive=`"true`" crs:CorrectionName=`"$([Security.SecurityElement]::Escape([string]$m.name))`" crs:CorrectionSyncID=`"$(& $id)`"$loc><crs:CorrectionMasks><rdf:Seq>$shape$range</rdf:Seq></crs:CorrectionMasks></rdf:Description></rdf:li>`n"
  }
  "   <crs:MaskGroupBasedCorrections><rdf:Seq>$items</rdf:Seq></crs:MaskGroupBasedCorrections>`n"
}

function Convert-Crop($c, $orientation, $aspect, $level, $keep) {
  # The level is reduced in small steps until nothing in keep is cut.
  $l, $t, $r, $b = [double[]]$c
  if ($l -lt 0 -or $t -lt 0 -or $r -gt 1 -or $b -gt 1 -or $l -ge $r -or $t -ge $b) { throw "Bad crop: $c" }
  if ([Math]::Abs($level) -gt 10) { throw "Level $level is too large." }
  # A side of keep that touches the frame was already cut by the camera. It may move in a little, or a level would never be possible.
  $keep = @(foreach ($q in $keep) { , @($(if ($q[0] -le 0.005) { 0.05 } else { $q[0] }), $(if ($q[1] -le 0.005) { 0.05 } else { $q[1] }), $(if ($q[2] -ge 0.995) { 0.95 } else { $q[2] }), $(if ($q[3] -ge 0.995) { 0.95 } else { $q[3] })) })
  $a = [double]$level; $step = 0.1 * [Math]::Sign($a)
  while ($true) {
    $th = $a * [Math]::PI / 180; $cos = [Math]::Cos($th); $sin = [Math]::Sin($th); $as = [Math]::Abs($sin)
    $w = ($r - $l) * $aspect; $h = $b - $t; $cx = ($l + $r) / 2 * $aspect; $cy = ($t + $b) / 2
    $ex = ($w * $cos + $h * $as) / 2; $ey = ($w * $as + $h * $cos) / 2
    $k = [Math]::Min(1.0, [Math]::Min($aspect / (2 * $ex), 1.0 / (2 * $ey))); $w *= $k; $h *= $k; $ex *= $k; $ey *= $k
    $cx = [Math]::Max($ex, [Math]::Min($aspect - $ex, $cx)); $cy = [Math]::Max($ey, [Math]::Min(1 - $ey, $cy))
    $cut = $null
    foreach ($box in $keep) {
      foreach ($p in @(@($box[0], $box[1]), @($box[2], $box[1]), @($box[0], $box[3]), @($box[2], $box[3]))) {
        $dx = $p[0] * $aspect - $cx; $dy = $p[1] - $cy
        if ([Math]::Abs($dx * $cos + $dy * $sin) -gt $w / 2 + 1e-6 -or [Math]::Abs($dy * $cos - $dx * $sin) -gt $h / 2 + 1e-6) { $cut = $box }
      }
    }
    if (-not $cut) { break }
    if ([Math]::Abs($a) -lt 0.05) { throw "The crop cuts a protected area: $(($cut | ForEach-Object { & $n6 $_ }) -join ', '). Widen the crop, or correct keep if this part may be cut." }
    $a = if ([Math]::Abs($a) -le 0.1) { 0 } else { [Math]::Round($a - $step, 2) }
  }
  $script:levelNote = if ($level) { ", level $a" + $(if ($a -ne $level) { " (asked for $level, limited by a protected area)" }) } else { '' }
  # Camera Raw stores two opposite corners of the turned frame, as they lie in the unrotated picture.
  $corner = { param([double]$sx, [double]$sy) $x = $sx * $w / 2; $y = $sy * $h / 2; Convert-Point (($cx + $x * $cos - $y * $sin) / $aspect) ($cy + $x * $sin + $y * $cos) $orientation }
  $pair = @{ 1 = (-1, -1, 1, 1); 3 = (1, 1, -1, -1); 6 = (1, -1, -1, 1); 8 = (-1, 1, 1, -1) }[[int]$orientation]
  if (-not $pair) { throw "Orientation $orientation is not supported." }
  $o = @(& $corner $pair[0] $pair[1]) + @(& $corner $pair[2] $pair[3]) | ForEach-Object { [Math]::Round([Math]::Max(0.0, [Math]::Min(1.0, [double]$_)), 6) }
  [ordered]@{ CropLeft = $o[0]; CropTop = $o[1]; CropRight = $o[2]; CropBottom = $o[3]; CropAngle = $a; CropConstrainToWarp = 0; HasCrop = 'True' }
}

function New-Xmp($values, $ext, $orientation) {
  $attrs = ''; $nodes = ''
  foreach ($k in $values.Keys) {
    if ($k -eq 'masks') { if ($values[$k]) { $nodes += New-Masks $values[$k] $orientation } }
    elseif ($values[$k] -is [array]) {
      # Tone curves: ["0, 0", "128, 140", "255, 255"]
      $li = ($values[$k] | ForEach-Object { "<rdf:li>$([Security.SecurityElement]::Escape([string]$_))</rdf:li>" }) -join ''
      $nodes += "   <crs:$k><rdf:Seq>$li</rdf:Seq></crs:$k>`n"
    } else { $attrs += "`n    crs:$k=`"$([Security.SecurityElement]::Escape([Convert]::ToString($values[$k], $Inv)))`"" }
  }
@"
<x:xmpmeta xmlns:x="adobe:ns:meta/">
 <rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
  <rdf:Description rdf:about=""
    xmlns:crs="http://ns.adobe.com/camera-raw-settings/1.0/"
    xmlns:photoshop="http://ns.adobe.com/photoshop/1.0/"$(if ($ext) { "`n    photoshop:SidecarForExtension=`"$ext`"" })$attrs>
$nodes  </rdf:Description>
 </rdf:RDF>
</x:xmpmeta>
"@
}

function Write-RawSettings([string]$copy, [string]$xmp) {
  if ($EmbeddedExtensions -contains [IO.Path]::GetExtension($copy).ToLower()) {
    # DNG, JPEG and TIFF: put the settings inside our copy.
    $tmp = [IO.Path]::ChangeExtension($copy, '.settings.xmp'); [IO.File]::WriteAllText($tmp, $xmp, (New-Object Text.UTF8Encoding $false))
    try {
      [void](Invoke-Photoshop $app @"
if (ExternalObject.AdobeXMPScript == undefined) ExternalObject.AdobeXMPScript = new ExternalObject('lib:AdobeXMPScript');
var t = new File($(ConvertTo-JsPath $tmp)); t.encoding = 'UTF8'; t.open('r'); var text = t.read(); t.close();
var x = new XMPFile(new File($(ConvertTo-JsPath $copy)).fsName, XMPConst.UNKNOWN, XMPConst.OPEN_FOR_UPDATE), old = x.getXMP() || new XMPMeta(), add = new XMPMeta(text), ns = 'http://ns.adobe.com/camera-raw-settings/1.0/';
XMPUtils.removeProperties(old, ns, '', XMPConst.REMOVE_ALL_PROPERTIES); XMPUtils.appendProperties(add, old, XMPConst.APPEND_ALL_PROPERTIES | XMPConst.APPEND_REPLACE_OLD_VALUES);
if (!x.canPutXMP(old)) throw 'this file cannot store Camera Raw settings'; x.putXMP(old); x.closeFile(XMPConst.CLOSE_UPDATE_SAFELY);
"@)
    } finally { Remove-Item -LiteralPath $tmp }
  } else { [IO.File]::WriteAllText([IO.Path]::ChangeExtension($copy, '.xmp'), $xmp, (New-Object Text.UTF8Encoding $false)) }
}

$openRaw = "var o = new CameraRAWOpenOptions(); o.settings = CameraRAWSettingsType.SELECTEDIMAGE; o.colorSpace = ColorSpaceType.SRGB; o.bitsPerChannel = BitsPerChannelType.SIXTEEN; o.resolution = 300;"
function Get-Aspect($file, [string]$copy, [string]$ext) {
  # Width / height of the upright, uncropped photo.
  if ($Neutral) { $p = Find-Picture $Neutral $file.BaseName; if ($p) { $im = Open-Upright $p; try { return $im.Width / $im.Height } finally { $im.Dispose() } } }
  Write-RawSettings $copy (New-Xmp ([ordered]@{ Version = '15.4'; ProcessVersion = '15.4'; HasSettings = 'True'; HasCrop = 'False' }) $ext 1)
  $s = Invoke-Photoshop $app "$openRaw var d = openNew($(ConvertTo-JsPath $copy), o); result = d.width.as('px') + 'x' + d.height.as('px'); d.close(SaveOptions.DONOTSAVECHANGES);"
  $w, $h = $s.Split('x'); [double]::Parse($w, $Inv) / [double]::Parse($h, $Inv)
}

function New-Temp { $p = Join-Path ([IO.Path]::GetTempPath()) ('pse_' + [guid]::NewGuid().ToString('N') + '.tif'); $script:temp += $p; $p }

function Save-Render([string]$copy, [string]$tif, [string]$jpg) {
  # Opens one RAW copy with its settings. Saves a 16-bit TIFF for further steps, or the finished JPEG.
  $save = if ($tif) { "var q = new TiffSaveOptions(); q.imageCompression = TIFFEncoding.NONE; q.byteOrder = ByteOrder.IBM; q.interleaveChannels = true; q.layers = false; q.embedColorProfile = true; d.saveAs(new File($(ConvertTo-JsPath $tif)), q, true, Extension.LOWERCASE);" } else { "saveJpeg(d, $(ConvertTo-JsPath $jpg), $Quality);" }
  Invoke-Photoshop $app @"
$openRaw var d = openNew($(ConvertTo-JsPath $copy), o);
try {
  var big = Math.max(d.width.as('px'), d.height.as('px')); if ($MaxSize > 0 && big > $MaxSize) d.resizeImage(UnitValue(d.width.as('px') * $MaxSize / big, 'px'), UnitValue(d.height.as('px') * $MaxSize / big, 'px'), null, ResampleMethod.BICUBIC);
  result = Math.round(d.width.as('px')) + 'x' + Math.round(d.height.as('px')); var x = d.xmpMetadata.rawData, t = /crs:Temperature[>="]+(\d+)/.exec(x), n = /crs:Tint[>="]+([+-]?\d+)/.exec(x); if (t && n) result += ', white balance ' + t[1] + ' / ' + n[1]; $save
} finally { d.close(SaveOptions.DONOTSAVECHANGES); }
"@
}

function Save-Psd([string]$psd, [string]$bottom, [string]$name, $layers) {
  # Pixel layers, so the file looks the same in every Photoshop version. What is visible on opening equals the JPEG.
  $add = ($layers | ForEach-Object { "add($(ConvertTo-JsPath $_.File), $(ConvertTo-Json $_.Name), $(& $n6 $_.Opacity), $(([string]$_.Visible).ToLower()));" }) -join ' '
  [void](Invoke-Photoshop $app @"
if (isOpen($(ConvertTo-JsPath $psd))) throw 'the earlier PSD is open in Photoshop, close it first';
var d = openNew($(ConvertTo-JsPath $bottom));
try {
  var add = function (path, name, opacity, visible) {
    var s = openNew(path); try { app.activeDocument = s; s.artLayers[0].duplicate(d, ElementPlacement.PLACEATBEGINNING); } finally { s.close(SaveOptions.DONOTSAVECHANGES); }
    app.activeDocument = d; var l = d.layers[0]; l.name = name; l.opacity = opacity; l.visible = visible;
  };
  d.artLayers[0].isBackgroundLayer = false; d.artLayers[0].name = $(ConvertTo-Json $name); $add
  var p = new PhotoshopSaveOptions(); p.layers = true; p.embedColorProfile = true; d.saveAs(new File($(ConvertTo-JsPath $psd)), p, true, Extension.LOWERCASE);
} finally { d.close(SaveOptions.DONOTSAVECHANGES); }
"@)
}

$app = Connect-Photoshop $Photoshop
"Photoshop $($app.Version), $($files.Count) photos"
$failed = @()
foreach ($f in $files) {
  try {
    $values = [ordered]@{ Version = '15.4'; ProcessVersion = '15.4'; WhiteBalance = 'As Shot'; HasSettings = 'True'; AlreadyApplied = 'False' }
    if ($cfg.base) { foreach ($p in $cfg.base.PSObject.Properties) { $values[$p.Name] = $p.Value } }
    $own = if ($cfg.photos) { $cfg.photos.PSObject.Properties[$f.BaseName] }
    if ($own) { foreach ($p in $own.Value.PSObject.Properties) { $values[$p.Name] = $p.Value } }
    $script:levelNote = ''; $orientation = 1
    if ($NoMasks) { $values.Remove('masks') }
    elseif ($SkipMask -and $values['masks']) { $values['masks'] = @($values['masks'] | Where-Object { $SkipMask -notcontains [string]$_.name }) }
    $strength = if (-not $Lut) { 0 } elseif ($null -ne $values['lutStrength']) { [double]$values['lutStrength'] } else { 1 }; $values.Remove('lutStrength')
    $copy = Join-Path $rawDir $f.Name; $ext = $f.Extension.TrimStart('.').ToUpper()
    $done = Join-Path $rawDir ($f.BaseName + '.done'); if (Test-Path -LiteralPath $done) { Remove-Item -LiteralPath $done }
    if (-not (Test-Path -LiteralPath $copy) -or $EmbeddedExtensions -contains $f.Extension.ToLower()) { Copy-Item -LiteralPath $f.FullName $copy -Force; (Get-Item -LiteralPath $copy).IsReadOnly = $false }
    if ($values['masks'] -or $values['crop'] -or $values['level']) {
      $orientation = [RawInfo]::Orientation($f.FullName)
      if ($orientation -eq 0) { $orientation = 1; if ($RawExtensions -contains $f.Extension.ToLower()) { Write-Warning "$($f.BaseName): the file does not store its orientation. Check that masks and crop landed in the right place." } }
    }
    if ($values['crop'] -or $values['level']) {
      $box = if ($values['crop']) { $values['crop'] } else { 0, 0, 1, 1 }
      $level = if ($values['level']) { [double]$values['level'] } else { 0 }
      $crop = Convert-Crop $box $orientation (Get-Aspect $f $copy $ext) $level $values['keep']
      foreach ($k in $crop.Keys) { $values[$k] = $crop[$k] }
    }
    foreach ($k in 'crop', 'level', 'keep', 'note') { $values.Remove($k) }
    # Camera Raw uses a white balance only when it is marked Custom and has both values.
    if ($null -ne $values['IncrementalTemperature'] -or $null -ne $values['IncrementalTint']) { foreach ($k in 'IncrementalTemperature', 'IncrementalTint') { if ($null -eq $values[$k]) { $values[$k] = 0 } }; $values['WhiteBalance'] = 'Custom' }
    if ($null -ne $values['Temperature'] -or $null -ne $values['Tint']) {
      if ('.jpg', '.jpeg', '.tif', '.tiff' -contains $f.Extension.ToLower()) { throw 'JPEG and TIFF need IncrementalTemperature and IncrementalTint (-100 to 100) instead of Temperature and Tint.' }
      if ($null -eq $values['Temperature'] -or $null -eq $values['Tint']) { throw 'Set Temperature and Tint together. A render prints the as-shot values.' }
      $values['WhiteBalance'] = 'Custom'
    }
    $jpg = Join-Path $Out ($f.BaseName + '.jpg')
    $script:temp = @()
    try {
      $layers = @()
      if ($Psd -and $values['masks']) {
        # First, because the RAW copy must end up with the real settings.
        $bare = [ordered]@{}; foreach ($k in $values.Keys) { if ($k -ne 'masks') { $bare[$k] = $values[$k] } }
        $plain = New-Temp; Write-RawSettings $copy (New-Xmp $bare $ext $orientation); [void](Save-Render $copy $plain)
        if ($strength -gt 0) { [LutTools]::ApplyTiff($plain, $Lut, $strength) }
        $layers += @{ File = $plain; Name = 'Finished edit without local masks (hidden)'; Opacity = 100; Visible = $false }
      }
      Write-RawSettings $copy (New-Xmp $values $ext $orientation)
      if ($strength -gt 0 -or $Psd) {
        $tif = New-Temp; $r = Save-Render $copy $tif; $final = $tif
        if ($strength -gt 0) {
          if ($Psd) {
            # The full LUT as a layer, with the strength as its opacity.
            $look = New-Temp; Copy-Item -LiteralPath $tif $look; [LutTools]::ApplyTiff($look, $Lut, 1)
            $layers = @(@{ File = $look; Name = 'LUT (opacity = strength)'; Opacity = 100 * $strength; Visible = $true }) + $layers
            $final = New-Temp; Copy-Item -LiteralPath $tif $final
          }
          [LutTools]::ApplyTiff($final, $Lut, $strength); $r += ', LUT' + $(if ($strength -lt 1) { " $([Math]::Round(100 * $strength))%" })
        }
        [void](Invoke-Photoshop $app "var d = openNew($(ConvertTo-JsPath $final)); try { saveJpeg(d, $(ConvertTo-JsPath $jpg), $Quality); } finally { d.close(SaveOptions.DONOTSAVECHANGES); }")
        if ($Psd) { Save-Psd (Join-Path $Out ($f.BaseName + '.psd')) $tif $(if ($strength -gt 0) { 'Edit before the LUT' } else { 'Edit' }) $layers; $r += ', PSD' }
      } else { $r = Save-Render $copy '' $jpg }
    } finally { $script:temp | Where-Object { Test-Path -LiteralPath $_ } | ForEach-Object { Remove-Item -LiteralPath $_ } }
    [IO.File]::WriteAllText((Join-Path $rawDir ($f.BaseName + '.done')), (Get-Stamp $f))
    "$($f.BaseName): $r$script:levelNote"
  } catch { $failed += $f.BaseName; "$($f.BaseName): FAILED. $($_.Exception.Message)" }
}
if ($failed) { throw "$($failed.Count) of $($files.Count) photos failed: $($failed -join ', ')" }
