# Self-test on pictures it draws itself. Needs no photos and no Photoshop. About one minute.
# Add -WithPhotoshop to also test rendering and subject selection through the installed Photoshop.
param([switch]$WithPhotoshop, [string]$Photoshop)
$ErrorActionPreference = 'Stop'
$s = Join-Path (Split-Path $PSScriptRoot -Parent) 'scripts'
. "$s\common.ps1"
$t = Join-Path ([IO.Path]::GetTempPath()) ('pse_test_' + [guid]::NewGuid().ToString('N')); $n = 0; $bad = @()
function Test-That([string]$what, [bool]$ok, $detail = '') { $script:n++; if ($ok) { "  ok    $what" } else { $script:bad += $what; "  FAIL  $what  $detail" } }
function Test-Throw([string]$what, [scriptblock]$run) { $e = $null; try { [void](& $run) } catch { $e = $_ }; Test-That $what ($null -ne $e) 'no error was raised' }
function New-Scene([string]$file, [int]$w, [int]$h, [double]$tilt, [int[]]$wall, [string]$format = 'Jpeg') {
  # A wall with vertical stripes, a floor, and a "person" (skin-colored head on a dark body) at 40% of the width.
  $b = New-Object Drawing.Bitmap $w, $h, ([Drawing.Imaging.PixelFormat]::Format24bppRgb); $g = [Drawing.Graphics]::FromImage($b); $g.SmoothingMode = 'AntiAlias'
  $g.Clear([Drawing.Color]::FromArgb($wall[0], $wall[1], $wall[2])); $g.TranslateTransform($w / 2, $h / 2); $g.RotateTransform($tilt); $g.TranslateTransform(-$w / 2, -$h / 2)
  $pen = New-Object Drawing.Pen ([Drawing.Color]::FromArgb([int]($wall[0] * .6), [int]($wall[1] * .6), [int]($wall[2] * .6))), ($w / 120)
  for ($x = -$w / 5; $x -lt $w * 1.2; $x += $w / 14) { $g.DrawLine($pen, [single]$x, [single](-$h / 2), [single]$x, [single]($h * 1.5)) }
  $g.ResetTransform(); $g.FillRectangle([Drawing.Brushes]::DimGray, 0, [int]($h * .75), $w, $h)
  $g.FillEllipse((New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(35, 40, 60))), [single]($w * .3), [single]($h * .42), [single]($w * .2), [single]($h * .6))
  $g.FillEllipse((New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(214, 158, 128))), [single]($w * .35), [single]($h * .2), [single]($w * .1), [single]($h * .24))
  $b.Save($file, [Drawing.Imaging.ImageFormat]::$format); $g.Dispose(); $b.Dispose()
}
New-Item -ItemType Directory $t | Out-Null
try {
  'Files and formats'
  Import-Tool RawInfo
  function New-Tiff([byte]$o) { [byte[]](0x49, 0x49, 0x2A, 0, 8, 0, 0, 0, 1, 0, 0x12, 1, 3, 0, 1, 0, 0, 0, $o, 0, 0, 0, 0, 0, 0, 0) }
  [IO.File]::WriteAllBytes("$t\a.nef", (New-Tiff 6)); Test-That 'orientation in a TIFF-based RAW' ([RawInfo]::Orientation("$t\a.nef") -eq 6)
  [IO.File]::WriteAllBytes("$t\b.nef", [byte[]](0x4D, 0x4D, 0, 0x2A, 0, 0, 0, 8, 0, 1, 1, 0x12, 0, 3, 0, 0, 0, 1, 0, 3, 0, 0, 0, 0, 0, 0)); Test-That 'orientation, big-endian' ([RawInfo]::Orientation("$t\b.nef") -eq 3)
  [IO.File]::WriteAllBytes("$t\c.cr3", [byte[]]((0, 0, 0, 24) + [Text.Encoding]::ASCII.GetBytes('ftypcrx ') + (0..20 | ForEach-Object { 0 }) + [Text.Encoding]::ASCII.GetBytes('CMT1') + (New-Tiff 8))); Test-That 'orientation in CR3' ([RawInfo]::Orientation("$t\c.cr3") -eq 8)
  New-Item -ItemType Directory "$t\src", "$t\ref", "$t\out", "$t\mask" | Out-Null
  New-Scene "$t\src\A one.jpg" 1200 800 0 (60, 90, 200); New-Scene "$t\src\B.jpg" 1200 800 2 (70, 100, 190); New-Scene "$t\ref\r.jpg" 900 600 0 (200, 80, 150)
  [IO.File]::WriteAllBytes("$t\src\B.nef", (New-Tiff 1)); $f = @(Get-SourcePhoto "$t\src"); Test-That 'RAW is preferred over its JPEG' ($f.Count -eq 2 -and $f[1].Extension -eq '.nef')
  [IO.File]::WriteAllBytes("$t\src\B.cr2", (New-Tiff 1)); Test-Throw 'two photos with one name are refused' { Get-SourcePhoto "$t\src" }
  Remove-Item "$t\src\B.nef", "$t\src\B.cr2"; Test-Throw 'an unknown photo name is refused' { Get-SourcePhoto "$t\src" 'nope' }
  $r = & "$s\extract-previews.ps1" -Source "$t\src" -Out "$t\prev"; Test-That 'camera previews' ((Test-Path "$t\prev\A one.jpg") -and "$r" -match '1200x800') "$r"

  'Look'
  $l = & "$s\extract-lut.ps1" -SourceRenders "$t\src" -References "$t\ref" -OutCube "$t\look.cube" -PreviewDir "$t\lutprev"
  Test-That 'LUT is built' (Test-Path "$t\look.cube"); Test-That 'LUT report covers skin' ("$l" -match 'deep skin')
  Import-Tool CheckTools
  $a = [CheckTools]::Stats("$t\src\A one.jpg"); $b = [CheckTools]::Stats("$t\lutprev\A one.jpg"); Test-That 'LUT moves blue toward the magenta reference' ($b[5] -gt $a[5] + 5) "$($a[5]) -> $($b[5])"
  $id = @('LUT_3D_SIZE 2') + (0, 1 | ForEach-Object { $z = $_; 0, 1 | ForEach-Object { $y = $_; 0, 1 | ForEach-Object { "$_ $y $z" } } }); [IO.File]::WriteAllLines("$t\id.cube", [string[]]$id)
  Import-Tool LutTools; Test-That 'a neutral LUT passes the check' (-not ([LutTools]::Check("$t\id.cube") -match 'PROBLEM'))
  $id = @('LUT_3D_SIZE 2') + (0, 1 | ForEach-Object { $z = $_; 0, 1 | ForEach-Object { $y = $_; 0, 1 | ForEach-Object { "$(1 - $_) $(1 - $y) $(1 - $z)" } } }); [IO.File]::WriteAllLines("$t\neg.cube", [string[]]$id)
  Test-That 'a broken LUT is reported' ([bool]([LutTools]::Check("$t\neg.cube") -match 'PROBLEM'))

  'Measuring'
  $m = & "$s\measure-level.ps1" -Folder "$t\src"; Test-That 'level photo measures level' ([Math]::Abs($m[0].VMid) -le 0.3) $m[0].VMid; Test-That '2 degree tilt is found' ([Math]::Abs($m[1].VMid - 2) -le 0.4) $m[1].VMid
  $k = & "$s\measure-skin.ps1" -Folder "$t\src" -Regions 'A one:Person:0.37,0.25,0.43,0.38'; Test-That 'skin is measured' ($k.Note -eq 'natural') "$k"
  $u = & "$s\check-untouched.ps1" -Before "$t\src\A one.jpg" -After "$t\src\A one.jpg"; Test-That 'identical pictures are unchanged' ($u -like 'UNCHANGED*')
  $u = & "$s\check-untouched.ps1" -Before "$t\src\A one.jpg" -After "$t\src\B.jpg"; Test-That 'different pictures are changed' ($u -like 'CHANGED*')
  $c = & "$s\check-photos.ps1" -Edits "$t\lutprev" -Before "$t\src" -All; Test-That 'photo statistics' ("$c" -match '2 photos measured')

  # Brightness against the original, in both directions, for single photos and for a whole set.
  function New-Gray([string]$file, [int]$add, [int]$white = 230) {
    $b = New-Object Drawing.Bitmap 200, 100, ([Drawing.Imaging.PixelFormat]::Format24bppRgb); $g = [Drawing.Graphics]::FromImage($b); $v = 110 + $add; $g.Clear([Drawing.Color]::FromArgb($v, $v, $v))
    $q = New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb($white, $white, $white)); $g.FillRectangle($q, 0, 0, 20, 100); $q.Dispose(); $g.Dispose(); $b.Save($file, [Drawing.Imaging.ImageFormat]::Png); $b.Dispose()
  }
  New-Item -ItemType Directory "$t\g0", "$t\g1", "$t\g2" | Out-Null
  1..6 | ForEach-Object { New-Gray "$t\g0\p$_.png" 0; New-Gray "$t\g1\p$_.png" 20; New-Gray "$t\g2\p$_.png" 0 }
  New-Gray "$t\g2\p1.png" 20; New-Gray "$t\g2\p2.png" -20; New-Gray "$t\g2\p3.png" 0 250; New-Gray "$t\g2\p4.png" 0 210
  $c = "$(& "$s\check-photos.ps1" -Edits "$t\g0" -Before "$t\g0" -OutFile "$t\new\c0.csv")"; Test-That 'an unchanged set has no flags' ($c -match ' 0 to look at' -and $c -cnotmatch 'WHOLE SET') $c
  Test-That 'the full table is saved' (@(Import-Csv "$t\new\c0.csv").Count -eq 6)
  $c = "$(& "$s\check-photos.ps1" -Edits "$t\g1" -Before "$t\g0")"; Test-That 'a whole set that got brighter is reported' ($c -match 'WHOLE SET BRIGHTER than the originals in the midtones') $c
  $c = "$(& "$s\check-photos.ps1" -Edits "$t\g0" -Before "$t\g1")"; Test-That 'and one that got darker' ($c -match 'WHOLE SET DARKER than the originals in the midtones') $c
  [void](& "$s\check-photos.ps1" -Edits "$t\g2" -Before "$t\g0" -OutFile "$t\c2.csv"); $c = @(Import-Csv "$t\c2.csv")
  Test-That 'single photos: brighter and darker' ($c[0].Look -match 'midtones brighter' -and $c[1].Look -match 'midtones darker') "$($c[0].Look) / $($c[1].Look)"
  Test-That 'single photos: whites pushed up and dulled' ($c[2].Look -match 'whites pushed up' -and $c[3].Look -match 'whites dulled' -and -not $c[4].Look) "$($c[2].Look) / $($c[3].Look) / $($c[4].Look)"

  'Settings'
  foreach ($j in '', '{}') { [IO.File]::WriteAllText("$t\none.json", $j); $e = ''; try { [void](& "$s\render.ps1" -Source "$t\src" -Settings "$t\none.json" -Out "$t\none") } catch { $e = "$_" }; Test-That "no settings are refused: '$j'" ($e -match 'No settings in') $e }

  'Review pictures'
  [void](& "$s\contact-sheet.ps1" -Folders "$t\src", "$t\lutprev" -OutFile "$t\sheet.jpg"); [void](& "$s\zoom.ps1" -Folders "$t\src", "$t\lutprev" -Regions 'A one:0.3,0.1,0.5,0.5' -OutFile "$t\zoom.jpg")
  [void](& "$s\halo-map.ps1" -Plain "$t\src" -Masked "$t\src" -Regions 'B:0,0,1,1' -OutFile "$t\halo.jpg"); Test-That 'sheets are written' ((Test-Path "$t\sheet.jpg") -and (Test-Path "$t\zoom.jpg") -and (Test-Path "$t\halo.jpg"))
  $p = & "$s\contact-sheet.ps1" -Folders "$t\src" -OutFile "$t\many.jpg" -PerSheet 1; Test-That 'large sets are split' (@($p).Count -eq 2)

  Test-Throw 'a mistyped photo name is refused' { & "$s\contact-sheet.ps1" -Folders "$t\src" -OutFile "$t\x.jpg" -Only 'B', 'TYPO' }
  [void](& "$s\contact-sheet.ps1" -Folders "$t\src\B.jpg", "$t\ref\r.jpg" -Labels 'edit', 'reference' -OutFile "$t\new folder\row.jpg"); Test-That 'pictures with different names in one row, in a new folder' (Test-Path "$t\new folder\row.jpg")
  $o = powershell -NoProfile -ExecutionPolicy Bypass -File "$s\contact-sheet.ps1" -Folders "$t\src,$t\lutprev" -Only 'A one,B' -OutFile "$t\file.jpg"; Test-That 'lists work through powershell -File' (Test-Path "$t\file.jpg") "$o"
  [void](& "$s\zoom.ps1" -Folders "$t\src" -Regions 'B:0,0,1,1' -OutFile "$t\act.jpg" -Actual -Cell 300); $im = [Drawing.Image]::FromFile("$t\act.jpg"); Test-That 'actual-size zoom' ($im.Width -eq 300); $im.Dispose()
  $k = & "$s\extract-lut.ps1" -SourceRenders "$t\src" -References "$t\ref" -OutCube "$t\deep\er\l.cube" -Skin 'A one:Person:0.37,0.25,0.43,0.38'; Test-That 'LUT report on real skin' ("$k" -match 'A one Person: hue')

  'Masks and effects'
  Import-Tool MaskTools
  $z = New-Object Drawing.Bitmap 1200, 800; $g = [Drawing.Graphics]::FromImage($z); $g.Clear([Drawing.Color]::Black); $g.FillRectangle([Drawing.Brushes]::White, 360, 160, 240, 640); $z.Save("$t\mask\base.png"); $g.Dispose(); $z.Dispose()
  $d = [MaskTools]::Describe("$t\mask\base.png"); Test-That 'mask box' ($d[0] -match '0\.3\d*,0\.2\d*,0\.5\d*,1\.000') $d[0]
  [void](& "$s\edit-mask.ps1" -Mask "$t\mask\base.png" -Out "$t\mask\A one.png" -Add '0.7,0.5 0.9,0.5 0.9,0.9 0.7,0.9'); Test-That 'adding to a mask' ([MaskTools]::Describe("$t\mask\A one.png").Count -eq 3)
  $fx = '{"photos":{"A one":{"groundLine":[[0,0.75],[1,0.75]],"light":{"minimum":0.2,"pools":[{"x":0.7,"y":0.2,"rx":0.2,"ry":0.4}]},"haze":{"amount":0.8},"beams":[{"x":0.8,"y":-0.1,"angle":-20}]}}}'; [IO.File]::WriteAllText("$t\fx.json", $fx)
  $e = & "$s\apply-effects.ps1" -Edits "$t\src" -Masks "$t\mask" -Settings "$t\fx.json" -Out "$t\fx"; Test-That 'effects leave the protected area alone' ("$e" -match 'protected area unchanged') "$e"
  $u = & "$s\check-untouched.ps1" -Before "$t\src\A one.jpg" -After "$t\fx\A one.jpg" -Mask "$t\mask\A one.png" -OutsideMask; Test-That 'effects change the background' ($u -like 'CHANGED*')

  'Delivery'
  [void](& "$s\publish.ps1" -From "$t\src" -To "$t\out"); [void](& "$s\publish.ps1" -From "$t\lutprev" -To "$t\out" -Only 'B')
  $old = @(Get-ChildItem "$t\out\previous" -Recurse -File -Filter *.jpg); Test-That 'the earlier version is kept' ($old.Count -eq 1 -and $old[0].Name -eq 'B.jpg' -and (Get-FileHash $old[0].FullName).Hash -eq (Get-FileHash "$t\src\B.jpg").Hash)
  New-Item -ItemType Directory "$t\orig" | Out-Null; Copy-Item "$t\src\B.jpg" "$t\orig"; Test-Throw 'originals are never replaced' { & "$s\publish.ps1" -From "$t\lutprev" -To "$t\orig" -Only B }; Test-That 'and stay in place' ((Get-FileHash "$t\orig\B.jpg").Hash -eq (Get-FileHash "$t\src\B.jpg").Hash)
  Test-Throw 'generative fill needs the explicit switch' { & "$s\generative-fill.ps1" -Image "$t\src\B.jpg" -Out "$t\g.jpg" -Extend '0,0,.1,0' -UserAskedForThis:$false }

  if ($WithPhotoshop) {
    . "$s\photoshop.ps1"
    'Photoshop'
    $cfg = '{"base":{},"photos":{"A one":{"masks":[{"name":"head","cx":0.4,"cy":0.32,"rx":0.08,"ry":0.16,"Exposure2012":2}]},"B":{"level":2,"crop":[0.02,0.02,0.98,0.98],"masks":[{"name":"top","type":"linear","from":[0.5,0],"to":[0.5,0.5],"Exposure2012":-2}]}}}'; [IO.File]::WriteAllText("$t\s.json", $cfg)
    $o = & "$s\render.ps1" -Source "$t\src" -Settings "$t\s.json" -Out "$t\r" -Photoshop $Photoshop; $o
    [void](& "$s\render.ps1" -Source "$t\src" -Settings "$t\s.json" -Out "$t\p" -NoMasks -Photoshop $Photoshop); [void](& "$s\render.ps1" -Source "$t\src" -Settings "$t\s.json" -Out "$t\q" -Lut "$t\look.cube" -MaxSize 600 -Only 'B' -Photoshop $Photoshop)
    Import-Tool LutTools; $lit = { param($dir, $n, $x) [LutTools]::Skin("$t\$dir\$n.jpg", [double[]]$x)[0] }; $head = 0.38, 0.28, 0.42, 0.36; $far = 0.8, 0.3, 0.9, 0.4
    Test-That 'the round mask lights the head' ((& $lit r 'A one' $head) -gt (& $lit p 'A one' $head) + 0.03); Test-That 'and nothing far away' ([Math]::Abs((& $lit r 'A one' $far) - (& $lit p 'A one' $far)) -lt 0.01)
    $up = 0.7, 0.02, 0.9, 0.1; $down = 0.7, 0.85, 0.9, 0.95; Test-That 'the linear mask darkens the top' ((& $lit r B $up) -lt (& $lit p B $up) - 0.05); Test-That 'and not the bottom' ([Math]::Abs((& $lit r B $down) - (& $lit p B $down)) -lt 0.01)
    $m = & "$s\measure-level.ps1" -Folder "$t\r" -Only B; Test-That 'the tilt is corrected' ([Math]::Abs($m.VMid) -le 0.4) $m.VMid
    $im = [Drawing.Image]::FromFile("$t\q\B.jpg"); Test-That 'small LUT render' ([Math]::Max($im.Width, $im.Height) -eq 600) "$($im.Width)x$($im.Height)"; $im.Dispose()
    Test-Throw 'a crop through a protected area is refused' { [IO.File]::WriteAllText("$t\k.json", '{"photos":{"B":{"crop":[0.4,0,1,1],"keep":[[0.3,0.2,0.5,0.9]]}}}'); & "$s\render.ps1" -Source "$t\src" -Settings "$t\k.json" -Out "$t\k" -Only B -Photoshop $Photoshop }
    $write = { param($n, $j) [IO.File]::WriteAllText("$t\$n.json", $j) }; $go = { param($n, $x) & "$s\render.ps1" -Source "$t\src" -Settings "$t\$n.json" -Out "$t\$n" -Only B -Photoshop $Photoshop @x }
    & $write w1 '{"base":{}}'; & $write w2 '{"base":{"IncrementalTemperature":60}}'; [void](& $go w1 @{ MaxSize = 600 }); [void](& $go w2 @{ MaxSize = 600 })
    Test-That 'white balance of a JPEG' (([CheckTools]::Stats("$t\w2\B.jpg"))[5] -gt ([CheckTools]::Stats("$t\w1\B.jpg"))[5] + 3)
    $o = & $go w1 @{ MaxSize = 600; Resume = $true }; Test-That 'resume skips finished photos' ("$o" -match 'already rendered')
    Test-Throw 'small renders are not delivered' { & "$s\publish.ps1" -From "$t\w1" -To "$t\d2" }
    $o = & $go w1 @{ Resume = $true }; $im = [Drawing.Image]::FromFile("$t\w1\B.jpg"); Test-That 'resume replaces small test renders' ($im.Width -eq 1200) $im.Width; $im.Dispose()
    & $write e1 '{"base":{"Exposure":2}}'; Test-Throw 'a misspelled setting is refused' { & $go e1 @{} }
    & $write e2 '{"photos":{"B":{"masks":[{"name":"m","cx":0.5,"cy":0.5,"rx":0.1,"ry":0.1,"exposure2012":2}]}}}'; Test-Throw 'also in a mask' { & $go e2 @{} }
    & $write e3 '{"base":{"SaturationAdjustmentBlue":-20},"photos":{"B":{"level":2,"keep":[[0.2,0.2,0.7,1.0]]}}}'; $o = & $go e3 @{ MaxSize = 600 }; Test-That 'a subject cut by the frame can still be levelled' ("$o" -match 'level 2\s*$') "$o"
    $wide = "$t\ref\p3.jpg"; [void](Invoke-Photoshop (Connect-Photoshop $Photoshop) "var d = openNew($(ConvertTo-JsPath "$t\src\A one.jpg")); d.convertProfile('Adobe RGB (1998)', Intent.RELATIVECOLORIMETRIC); saveJpeg(d, $(ConvertTo-JsPath $wide), 12); d.close(SaveOptions.DONOTSAVECHANGES);")
    $a = [LutTools]::Skin("$t\src\A one.jpg", [double[]]$head); $b = [LutTools]::Skin($wide, [double[]]$head); Test-That 'color profiles of references are respected' ([Math]::Abs($a[1] - $b[1]) -lt 0.006 -and [Math]::Abs($a[2] - $b[2]) -lt 4) "chroma $($a[1]) / $($b[1]), hue $($a[2]) / $($b[2])"
    $o = & "$s\select-subject.ps1" -Images "$t\src" -Out "$t\sel" -Only 'A one' -Photoshop $Photoshop; Test-That 'subject selection answers' ("$o" -match 'A one') "$o"
  }
} finally { Remove-Item -LiteralPath $t -Recurse -Force -ErrorAction SilentlyContinue }
if ($bad) { throw "$($bad.Count) of $n tests failed: $($bad -join '; ')" }
"All $n tests passed."
