# Shared helpers. Dot-source this file: . "$PSScriptRoot\common.ps1"
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$script:Inv = [Globalization.CultureInfo]::InvariantCulture
$script:RawExtensions = '.raf', '.cr2', '.cr3', '.crw', '.nef', '.nrw', '.arw', '.srf', '.sr2', '.orf', '.rw2', '.pef', '.srw', '.3fr', '.fff', '.iiq', '.x3f', '.rwl', '.dng'
# These keep Camera Raw settings inside the file. All other RAW formats use an .xmp file beside the photo.
$script:EmbeddedExtensions = '.dng', '.jpg', '.jpeg', '.tif', '.tiff'

function Import-Tool([string]$Name) {
  # Loads a C# file from this folder once per PowerShell session.
  if (-not ($Name -as [type])) {
    Add-Type -Path (Join-Path $PSScriptRoot "$Name.cs") -ReferencedAssemblies System.Drawing, System.Core
  }
}

function Expand-List([string[]]$List, [string]$Separator = ',') {
  # "powershell -File" hands over A,B as one text. Split it, unless it is the name of an existing file or folder.
  @($List | Where-Object { $_ } | ForEach-Object { if (Test-Path -LiteralPath $_) { $_ } else { $_.Split($Separator) | ForEach-Object { $_.Trim() } | Where-Object { $_ } } })
}

function Get-SourcePhoto([string]$Folder, [string[]]$Only) {
  $Only = Expand-List $Only
  # RAW files, plus JPEG and TIFF files that have no RAW file with the same name.
  $all = @(Get-ChildItem -LiteralPath $Folder -File)
  $raw = @($all | Where-Object { $RawExtensions -contains $_.Extension.ToLower() })
  $names = @($raw | ForEach-Object BaseName)
  $other = @($all | Where-Object { '.jpg', '.jpeg', '.tif', '.tiff' -contains $_.Extension.ToLower() -and $names -notcontains $_.BaseName })
  $files = @($raw + $other | Sort-Object Name)
  if ($Only) {
    $missing = @($Only | Where-Object { @($files | ForEach-Object BaseName) -notcontains $_ })
    if ($missing) { throw "Not found in ${Folder}: $($missing -join ', ')" }
    $files = @($files | Where-Object { $Only -contains $_.BaseName })
  }
  if (-not $files) { throw "No photos found in $Folder" }
  $double = @($files | Group-Object BaseName | Where-Object Count -gt 1 | ForEach-Object Name)
  if ($double) { throw "Several photos share one name, so their edits would overwrite each other: $($double -join ', ')" }
  $files
}

function Get-Picture([string[]]$Path, [string[]]$Only) {
  # JPEG and PNG files from folders or single files.
  $Only = Expand-List $Only
  $files = foreach ($p in Expand-List $Path) {
    $item = Get-Item -LiteralPath $p
    if ($item.PSIsContainer) { Get-ChildItem -LiteralPath $p -File | Where-Object { $_.Extension -match '^\.(jpe?g|png)$' } | Sort-Object Name }
    elseif ($item.Extension -match '^\.(jpe?g|png)$') { $item }
    else { throw "Only JPEG and PNG can be read here: $p" }
  }
  if ($Only) {
    $missing = @($Only | Where-Object { @($files | ForEach-Object BaseName) -notcontains $_ })
    if ($missing) { throw "Not found in $($Path -join ', '): $($missing -join ', ')" }
    $files = $files | Where-Object { $Only -contains $_.BaseName }
  }
  @($files)
}

function Find-Picture([string]$Folder, [string]$Name) {
  foreach ($e in '.jpg', '.jpeg', '.png') { $p = Join-Path $Folder ($Name + $e); if (Test-Path -LiteralPath $p) { return $p } }
}

function ConvertTo-Box([string]$Text) {
  # "left,top,right,bottom" as fractions of the picture.
  $b = [double[]]($Text.Split(',') | ForEach-Object { [double]::Parse($_, $Inv) })
  if ($b.Count -ne 4 -or $b[0] -ge $b[2] -or $b[1] -ge $b[3]) { throw "Not a valid box: $Text" }
  , $b
}

function Split-Region([string]$Text, [int]$Parts) {
  # 'PHOTO:box' or 'PHOTO:label:box'. The photo name itself never contains a colon on Windows.
  $p = $Text.Split(':'); if ($p.Count -ne $Parts) { throw "Expected $Parts parts separated by ':' in: $Text" }
  $p
}

function Open-Upright([string]$Path) {
  # Opens a picture turned the right way up.
  $im = [Drawing.Image]::FromFile($Path)
  if ($im.PropertyIdList -contains 274) {
    switch ($im.GetPropertyItem(274).Value[0]) { 3 { $im.RotateFlip('Rotate180FlipNone') } 6 { $im.RotateFlip('Rotate90FlipNone') } 8 { $im.RotateFlip('Rotate270FlipNone') } }
  }
  $im
}

function Convert-View($Image, [string]$View) {
  # Gray shows only brightness. Blur leaves large areas of light and color. Both reveal faults that detail and color hide. Replaces $Image.
  if (-not $View -or $View -eq 'Color') { return $Image }
  $z = [Math]::Min(1.0, 1400 / [Math]::Max($Image.Width, $Image.Height)); $w = [Math]::Max(1, [int]($Image.Width * $z)); $h = [Math]::Max(1, [int]($Image.Height * $z))
  $draw = {
    param($from, [int]$tw, [int]$th, $matrix)
    $o = New-Object Drawing.Bitmap $tw, $th, ([Drawing.Imaging.PixelFormat]::Format24bppRgb); $g = [Drawing.Graphics]::FromImage($o); $g.InterpolationMode = 'HighQualityBicubic'; $g.PixelOffsetMode = 'Half'
    $a = New-Object Drawing.Imaging.ImageAttributes; $a.SetWrapMode([Drawing.Drawing2D.WrapMode]::TileFlipXY); if ($matrix) { $a.SetColorMatrix($matrix) }
    $g.DrawImage($from, (New-Object Drawing.Rectangle 0, 0, $tw, $th), 0, 0, $from.Width, $from.Height, [Drawing.GraphicsUnit]::Pixel, $a); $a.Dispose(); $g.Dispose(); $o
  }
  if ($View -eq 'Gray') {
    $m = New-Object Drawing.Imaging.ColorMatrix; $m.Matrix00 = $m.Matrix01 = $m.Matrix02 = 0.2126; $m.Matrix10 = $m.Matrix11 = $m.Matrix12 = 0.7152; $m.Matrix20 = $m.Matrix21 = $m.Matrix22 = 0.0722
    $out = & $draw $Image $w $h $m
  } else {
    # Halving step by step averages all pixels. One big step would skip most of them.
    $cur = & $draw $Image $w $h $null
    while ([Math]::Max($cur.Width, $cur.Height) -gt 48) { $next = & $draw $cur ([Math]::Max(1, [int]($cur.Width / 2))) ([Math]::Max(1, [int]($cur.Height / 2))) $null; $cur.Dispose(); $cur = $next }
    $out = & $draw $cur $w $h $null; $cur.Dispose()
  }
  $Image.Dispose(); $out
}

function Save-Jpeg($Bitmap, [string]$Path, [int]$Quality = 88) {
  # For review pictures only. Finished photos are saved by Photoshop or JpegTools.
  New-Parent $Path
  $codec = [Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object MimeType -eq 'image/jpeg'
  $p = New-Object Drawing.Imaging.EncoderParameters 1
  $p.Param[0] = New-Object Drawing.Imaging.EncoderParameter ([Drawing.Imaging.Encoder]::Quality), ([long]$Quality)
  $Bitmap.Save($Path, $codec, $p)
}

# Names Camera Raw knows, for the whole photo and inside a mask.
$script:SettingColors = '(Red|Orange|Yellow|Green|Aqua|Blue|Purple|Magenta)'
$script:GlobalNames = 'Exposure2012 Contrast2012 Highlights2012 Shadows2012 Whites2012 Blacks2012 Clarity2012 Texture Dehaze Vibrance Saturation WhiteBalance Temperature Tint IncrementalTemperature IncrementalTint Sharpness SharpenRadius SharpenDetail SharpenEdgeMasking LuminanceSmoothing LuminanceNoiseReductionDetail LuminanceNoiseReductionContrast ColorNoiseReduction ColorNoiseReductionDetail ColorNoiseReductionSmoothness ToneCurveName2012 ToneCurvePV2012 ToneCurvePV2012Red ToneCurvePV2012Green ToneCurvePV2012Blue ParametricShadows ParametricDarks ParametricLights ParametricHighlights ParametricShadowSplit ParametricMidtoneSplit ParametricHighlightSplit SplitToningShadowHue SplitToningShadowSaturation SplitToningHighlightHue SplitToningHighlightSaturation SplitToningBalance ColorGradeMidtoneHue ColorGradeMidtoneSat ColorGradeShadowLum ColorGradeMidtoneLum ColorGradeHighlightLum ColorGradeBlending ColorGradeGlobalHue ColorGradeGlobalSat ColorGradeGlobalLum LensProfileEnable LensProfileSetup AutoLateralCA LensManualDistortionAmount VignetteAmount VignetteMidpoint DefringePurpleAmount DefringePurpleHueLo DefringePurpleHueHi DefringeGreenAmount DefringeGreenHueLo DefringeGreenHueHi PerspectiveUpright PerspectiveVertical PerspectiveHorizontal PerspectiveRotate PerspectiveAspect PerspectiveScale PerspectiveX PerspectiveY PostCropVignetteAmount PostCropVignetteMidpoint PostCropVignetteFeather PostCropVignetteRoundness PostCropVignetteStyle PostCropVignetteHighlightContrast GrainAmount GrainSize GrainFrequency CameraProfile ConvertToGrayscale ShadowTint RedHue RedSaturation GreenHue GreenSaturation BlueHue BlueSaturation ProcessVersion Version'.Split(' ')
$script:LocalNames = 'Exposure2012 Contrast2012 Highlights2012 Shadows2012 Whites2012 Blacks2012 Clarity2012 Dehaze Texture Saturation Temperature Tint Sharpness LuminanceNoise Moire Defringe'.Split(' ')
function Test-SettingName([string]$Name, [string[]]$Names) {
  $Names -ccontains $Name -or ($Names -ccontains 'Vibrance' -and $Name -cmatch "^(Hue|Saturation|Luminance)Adjustment$SettingColors`$|^GrayMixer$SettingColors`$")
}

function Read-Json([string]$Path) { Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json }
function Get-Value($Object, [string]$Name, $Default) { if ($null -ne $Object -and $null -ne $Object.$Name) { $Object.$Name } else { $Default } }
function New-Parent([string]$Path) { $d = Split-Path $Path -Parent; if ($d) { New-Item -ItemType Directory -Force $d | Out-Null } }
function New-Folder([string]$Path) { New-Item -ItemType Directory -Force $Path | Out-Null; (Resolve-Path -LiteralPath $Path).ProviderPath }
