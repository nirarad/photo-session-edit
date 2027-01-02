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

  # A tiny 16-bit TIFF with a black and a white pixel, and a LUT that turns tones around.
  function New-DeepTiff([string]$file) {
    $le = { param([long]$v, [int]$c) for ($i = 0; $i -lt $c; $i++) { [byte](($v -shr (8 * $i)) -band 255) } }; $tag = { param($id, $type, $num, $v) & $le $id 2; & $le $type 2; & $le $num 4; & $le $v 4 }
    $bytes = @(0x49, 0x49, 42, 0) + @(& $le 26 4) + @(0) * 6 + @(255) * 6 + @(16, 0, 16, 0, 16, 0)
    $bytes += @(& $le 8 2) + @(& $tag 256 3 1 2) + @(& $tag 257 3 1 1) + @(& $tag 258 3 3 20) + @(& $tag 259 3 1 1) + @(& $tag 262 3 1 2) + @(& $tag 273 4 1 8) + @(& $tag 277 3 1 3) + @(& $tag 279 4 1 12) + @(0, 0, 0, 0)
    [IO.File]::WriteAllBytes($file, [byte[]]$bytes)
  }
  foreach ($q in @(1, 65535), @(0.25, 16384), @(0, 0)) {
    New-DeepTiff "$t\deep.tif"; [LutTools]::ApplyTiff("$t\deep.tif", "$t\neg.cube", $q[0]); $z = [IO.File]::ReadAllBytes("$t\deep.tif"); $v = [BitConverter]::ToUInt16($z, 8); $x = [BitConverter]::ToUInt16($z, 14)
    Test-That "LUT strength $($q[0])" ([Math]::Abs($v - $q[1]) -le 1 -and [Math]::Abs($x - (65535 - $q[1])) -le 1) "black $v, white $x"
  }

  'Measuring'
  $m = & "$s\measure-level.ps1" -Folder "$t\src"; Test-That 'level photo measures level' ([Math]::Abs($m[0].VMid) -le 0.3) $m[0].VMid; Test-That '2 degree tilt is found' ([Math]::Abs($m[1].VMid - 2) -le 0.4) $m[1].VMid
  $k = & "$s\measure-skin.ps1" -Folder "$t\src" -Regions 'A one:Person:0.37,0.25,0.43,0.38'; Test-That 'skin is measured' ($k.Note -eq 'natural') "$k"
  $u = & "$s\check-untouched.ps1" -Before "$t\src\A one.jpg" -After "$t\src\A one.jpg"; Test-That 'identical pictures are unchanged' ($u -like 'UNCHANGED*')
  $u = & "$s\check-untouched.ps1" -Before "$t\src\A one.jpg" -After "$t\src\B.jpg"; Test-That 'different pictures are changed' ($u -like 'CHANGED*')
  New-Item -ItemType Directory "$t\spot" | Out-Null; $im = [Drawing.Image]::FromFile("$t\src\A one.jpg"); $z = New-Object Drawing.Bitmap $im; $im.Dispose(); $z.Save("$t\spot\a.png"); $g = [Drawing.Graphics]::FromImage($z); $g.FillRectangle([Drawing.Brushes]::Red, 120, 80, 240, 160); $g.Dispose(); $z.Save("$t\spot\b.png"); $z.Dispose()
  $u = & "$s\check-untouched.ps1" -Before "$t\spot\a.png" -After "$t\spot\b.png" -Allow '0.1,0.1,0.3,0.3'; Test-That 'a change inside the allowed box is fine' ($u -like 'UNCHANGED*') $u
  $u = & "$s\check-untouched.ps1" -Before "$t\spot\a.png" -After "$t\spot\b.png" -Allow '0.1,0.1,0.2,0.3'; Test-That 'a change that leaves the box is found' ($u -like 'CHANGED*') $u
  # Faults that an average over the whole picture hides: one small spot, and a wall that got a little brighter.
  $spot = { param($name, $level, $x, $y, $w, $h) $z = New-Object Drawing.Bitmap 3000, 2000; $g = [Drawing.Graphics]::FromImage($z); $g.Clear([Drawing.Color]::FromArgb(120, 120, 120)); $q = New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb($level, $level, $level)); $g.FillRectangle($q, $x, $y, $w, $h); $q.Dispose(); $g.Dispose(); $z.Save("$t\spot\$name.png"); $z.Dispose() }
  & $spot plain 120 0 0 9 9; & $spot dot 255 2500 1500 40 40; & $spot wall 124 2000 0 1000 2000
  foreach ($q in 'dot', 'wall') { $u = "$(& "$s\check-untouched.ps1" -Before "$t\spot\plain.png" -After "$t\spot\$q.png" -Allow '0.1,0.1,0.3,0.3')"; Test-That "a small change outside the box is found: $q" ($u -match '^CHANGED.*Strongest at 0\.[6-9]') $u }
  Import-Tool JpegTools; $im = [Drawing.Image]::FromFile("$t\src\A one.jpg"); $im.Save("$t\spot\again.png", [Drawing.Imaging.ImageFormat]::Png); $im.Dispose(); [void][JpegTools]::Save("$t\spot\again.png", "$t\src\A one.jpg", "$t\spot\again.jpg")
  $u = "$(& "$s\check-untouched.ps1" -Before "$t\src\A one.jpg" -After "$t\spot\again.jpg" -Allow '0.1,0.1,0.3,0.3')"; Test-That 'saving a JPEG again is not a change' ($u -like 'UNCHANGED*') $u
  $k = & "$s\measure-skin.ps1" -Folder "$t\src" -Before "$t\src" -Regions 'A one:Person:0.37,0.25,0.43,0.38'; Test-That 'skin of the same picture did not change' ($k.LightChange -eq 0 -and $k.ChromaChange -eq 0 -and $k.HueChange -eq 0) "$k"
  $k = & "$s\measure-skin.ps1" -Folder "$t\lutprev" -Before "$t\src" -Regions 'A one:Person:0.37,0.25,0.43,0.38'; Test-That 'a change of skin is measured' ([Math]::Abs($k.LightChange) + [Math]::Abs($k.ChromaChange) + [Math]::Abs($k.HueChange) -gt 0) "$k"
  New-Item -ItemType Directory "$t\square" | Out-Null; New-Scene "$t\square\A one.jpg" 800 800 0 (60, 90, 200); Test-Throw 'skin in different crops is not compared' { & "$s\measure-skin.ps1" -Folder "$t\square" -Before "$t\src" -Regions 'A one:Person:0.37,0.25,0.43,0.38' }
  # A crop with the same proportions has the same shape, so only the record of the render can tell.
  New-Item -ItemType Directory "$t\fr0\raw", "$t\fr1\raw" -Force | Out-Null; Copy-Item "$t\src\A one.jpg" "$t\fr0"; Copy-Item "$t\src\A one.jpg" "$t\fr1"; $head = 'A one:Person:0.37,0.25,0.43,0.38'; $rec = { param($dir, $own) [IO.File]::WriteAllText("$t\$dir\raw\A one.done", "MaxSize=0`n{}`n$own") }
  & $rec fr0 ''; & $rec fr1 '{"crop":[0,0,0.8,0.8]}'; Test-Throw 'skin in a crop with the same proportions is not compared' { & "$s\measure-skin.ps1" -Folder "$t\fr1" -Before "$t\fr0" -Regions $head }
  & $rec fr1 '{"level":2}'; Test-Throw 'nor after levelling' { & "$s\measure-skin.ps1" -Folder "$t\fr1" -Before "$t\src" -Regions $head }
  & $rec fr0 '{"level":2,"crop":[0,0,0.8,0.8]}'; & $rec fr1 '{"crop":[0.0,0.0,0.8,0.8],"level":2.0,"Exposure2012":1}'; $k = & "$s\measure-skin.ps1" -Folder "$t\fr1" -Before "$t\fr0" -Regions $head -WarningVariable w; Test-That 'the same crop and level are compared' ($k.LightChange -eq 0 -and -not $w) "$k $w"
  $k = & "$s\measure-skin.ps1" -Folder "$t\src" -Before "$t\src" -Regions $head -WarningVariable w -WarningAction SilentlyContinue; Test-That 'an unknown crop gives a warning' ("$w" -match 'no record')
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

  $mask = '{"photos":{"B":{"masks":[{"name":"head","cx":0.5,"cy":0.5,"rx":0.1,"ry":0.1,"Exposure2012":1,"amount":AMOUNT}]}}}'
  $try = { param($json, $more) [IO.File]::WriteAllText("$t\try.json", $json); $e = ''; try { [void](& "$s\render.ps1" -Source "$t\src" -Settings "$t\try.json" -Out "$t\try" -Only B @more) } catch { $e = "$_" }; $e }
  Test-That 'a mask amount over 1 is refused' ((& $try $mask.Replace('AMOUNT', '1.5') @{}) -match 'amount must be'); Test-That 'an unknown mask cannot be skipped' ((& $try $mask.Replace('AMOUNT', '1') @{ SkipMask = 'hed' }) -match 'No mask has this name')
  Test-That 'a LUT strength that is no fraction is refused' ((& $try '{"base":{"lutStrength":60}}' @{}) -match 'lutStrength must be' -and (& $try '{"photos":{"B":{"lutStrength":"half"}}}' @{}) -match 'lutStrength must be')

  'Settings table'
  $sj = '{"base":{"Shadows2012":12,"note":"a"},"photos":{"B":{"Contrast2012":5,"crop":[0.02,0.02,0.98,0.98],"keep":[[0.1,0.1,0.9,0.9]],"masks":[{"name":"Face","cx":0.5,"cy":0.5,"rx":0.1,"ry":0.1,"Exposure2012":0.5}]}}}'; [IO.File]::WriteAllText("$t\old.json", $sj)
  $ch = { param([string[]]$lines) [IO.File]::WriteAllLines("$t\ch.csv", [string[]](@('Photo,Mask,Setting,Action,Value') + $lines)); $e = ''; try { [void](& "$s\edit-settings.ps1" -Settings "$t\old.json" -Changes "$t\ch.csv" -Out "$t\new.json" -Source "$t\src") } catch { $e = "$_" }; $e }
  $e = & $ch 'base,,Highlights2012,set,-20', 'B,,Shadows2012,add,-4', 'B,Face,amount,set,0.5', 'B,Face,Exposure2012,add,-0.2', 'A one,,Exposure2012,add,0.3'; $v = if (-not $e) { Get-Content "$t\new.json" -Raw | ConvertFrom-Json }
  Test-That 'changes are applied' ($v.base.Highlights2012 -eq -20 -and $v.photos.B.Shadows2012 -eq 8 -and $v.photos.B.masks[0].amount -eq 0.5 -and $v.photos.B.masks[0].Exposure2012 -eq 0.3 -and $v.photos.'A one'.Exposure2012 -eq 0.3) $e
  Test-That 'and everything else stays' ($v.base.Shadows2012 -eq 12 -and $v.base.note -eq 'a' -and "$($v.photos.B.crop)" -eq '0.02 0.02 0.98 0.98' -and $v.photos.B.keep.Count -eq 1 -and $v.photos.B.keep[0].Count -eq 4 -and $v.photos.B.masks.Count -eq 1)
  Test-That 'whole numbers stay whole' ((Get-Content "$t\new.json" -Raw) -match '"Shadows2012":\s+8[,\s]')
  Remove-Item "$t\new.json"; $e = & $ch 'B,,Exposure2012,add,0.1', 'B,,exposure2012,add,0.1', 'B,Hat,Exposure2012,add,0.1', 'C,,Exposure2012,add,0.1', 'B,,Contrast2012,add,99', 'B,,Temperature,add,100', 'B,,Exposure2012,more,1', 'B,,Exposure2012,add,x'
  Test-That 'every wrong row is named and nothing is written' (@($e -split "`n" | Where-Object { $_ -match '^line [3-9]' }).Count -eq 7 -and -not (Test-Path "$t\new.json")) $e
  Copy-Item "$t\old.json" "$t\same.json"; [IO.File]::WriteAllLines("$t\ch.csv", [string[]]('Photo,Setting,Action,Value', 'B,Exposure2012,set,1')); [void](& "$s\edit-settings.ps1" -Settings "$t\same.json" -Changes "$t\ch.csv" -Out "$t\same.json"); Test-That 'a file can be changed in place' ((Get-Content "$t\same.json" -Raw | ConvertFrom-Json).photos.B.Exposure2012 -eq 1)
  $e = & $try '{"photos":{"B":{"masks":[{"name":"m1","cx":[0.5,0.5],"cy":300,"rx":0.1,"ry":0,"Exposure2012":1},{"name":"m2","type":"linear","from":[0.5,0],"to":0.4,"Exposure2012":1},{"name":"m3","type":"sky","Exposure2012":"1x","Highlights2012":"-12"}]}}}' @{}
  Test-That 'all wrong masks are named at once' (@('m1.: cx', 'm1.: cy', 'm1.: ry', 'm2.: to', "m3.: type", 'm3.: Exposure2012' | Where-Object { $e -notmatch $_ }).Count -eq 0 -and $e -notmatch 'm1.: rx|m2.: from|Highlights') $e

  'Faces and turns'
  $z = New-Object Drawing.Bitmap 600, 400; $z.Save("$t\spot\noface.png"); $z.Dispose(); $o = "$(& "$s\find-faces.ps1" -Folder "$t\spot" -Only noface -OutFile "$t\faces\none.csv")"; Test-That 'photos without a face are named' ($o -match '0 faces in 0 of 1' -and $o -match 'noface') $o
  # A drawn face at camera size, 2400 pixels wide.
  $z = New-Object Drawing.Bitmap 2400, 1600; $g = [Drawing.Graphics]::FromImage($z); $g.SmoothingMode = 'AntiAlias'; $g.Clear([Drawing.Color]::FromArgb(150, 160, 170)); $oval = { param($c, $x, $y, $w, $h) $q = New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb($c[0], $c[1], $c[2])); $g.FillEllipse($q, $x, $y, $w, $h); $q.Dispose() }
  & $oval (70, 50, 40) 880 300 640 820; & $oval (222, 176, 150) 930 420 540 740
  foreach ($x in 1075, 1325) { & $oval (150, 105, 85) ($x - 85) 690 170 90; & $oval (245, 245, 245) ($x - 60) 710 120 52; & $oval (30, 20, 20) ($x - 26) 708 52 56; & $oval (60, 40, 30) ($x - 90) 650 180 24 }
  & $oval (196, 146, 120) 1145 760 110 180; & $oval (110, 60, 50) 1150 900 36 22; & $oval (110, 60, 50) 1214 900 36 22; & $oval (150, 60, 60) 1095 985 210 60; $g.Dispose()
  New-Item -ItemType Directory "$t\face" | Out-Null; $z.Save("$t\face\drawn.jpg", [Drawing.Imaging.ImageFormat]::Jpeg); $z.Dispose(); $o = "$(& "$s\find-faces.ps1" -Folder "$t\face" -OutFile "$t\faces\f.csv")"; $k = @(Import-Csv "$t\faces\f.csv"); $q = if ($k) { [double[]]$k[0].Box.Split(',') }
  Test-That 'a face is found in a large photo' ($k.Count -eq 1 -and $q[0] -lt 0.45 -and $q[2] -gt 0.55 -and (Test-Path "$t\faces\f.jpg")) "$o $q"
  [IO.File]::WriteAllLines("$t\faces.csv", [string[]]('"Photo","Face","Box","Skin","Width"', '"A one","1","0.35,0.2,0.45,0.44","0.37,0.25,0.43,0.38","0.1"')); $o = "$(& "$s\measure-skin.ps1" -Folder "$t\lutprev" -Before "$t\src" -Faces "$t\faces.csv" -OutFile "$t\skin.csv" -WarningAction SilentlyContinue)"
  Test-That 'skin is measured from a face table' ($o -match '1 faces measured' -and @(Import-Csv "$t\skin.csv").Count -eq 1) $o
  . "$s\photoshop.ps1"
  $other = Start-Job { $m = New-Object Threading.Mutex $false, 'Local\photo-session-edit-photoshop'; [void]$m.WaitOne(); 'held'; Start-Sleep 4; $m.ReleaseMutex() }
  while (-not (Receive-Job $other -Keep) -and $other.State -in 'NotStarted', 'Running') { Start-Sleep -Milliseconds 100 }
  $e = ''; try { Lock-Photoshop 0.005 3>$null } catch { $e = "$_" }; Test-That 'a second session does not disturb the first' ($e -match 'still using Photoshop') $e
  $e = ''; try { Lock-Photoshop 1 3>$null } catch { $e = "$_" }; Test-That 'and gets its turn afterwards' (-not $e) $e; Unlock-Photoshop; Remove-Job $other -Force

  'Review pictures'
  [void](& "$s\contact-sheet.ps1" -Folders "$t\src", "$t\lutprev" -OutFile "$t\sheet.jpg"); [void](& "$s\zoom.ps1" -Folders "$t\src", "$t\lutprev" -Regions 'A one:0.3,0.1,0.5,0.5' -OutFile "$t\zoom.jpg")
  [void](& "$s\halo-map.ps1" -Plain "$t\src" -Masked "$t\src" -Regions 'B:0,0,1,1' -OutFile "$t\halo.jpg"); Test-That 'sheets are written' ((Test-Path "$t\sheet.jpg") -and (Test-Path "$t\zoom.jpg") -and (Test-Path "$t\halo.jpg"))
  $p = & "$s\contact-sheet.ps1" -Folders "$t\src" -OutFile "$t\many.jpg" -PerSheet 1; Test-That 'large sets are split' (@($p).Count -eq 2)

  [void](& "$s\contact-sheet.ps1" -Folders "$t\src" -OutFile "$t\gray.jpg" -View Gray); [void](& "$s\contact-sheet.ps1" -Folders "$t\src" -OutFile "$t\color.jpg"); [void](& "$s\contact-sheet.ps1" -Folders "$t\src" -OutFile "$t\blur.jpg" -View Blur)
  $gray = [CheckTools]::Stats("$t\gray.jpg"); $col = [CheckTools]::Stats("$t\color.jpg"); $blur = [CheckTools]::Stats("$t\blur.jpg"); Test-That 'the gray view has no color and the same brightness' ($gray[2] -lt 1.5 -and $col[2] -gt 10 -and [Math]::Abs($gray[0] - $col[0]) -lt 2) "color $($gray[2]) / $($col[2]), light $($gray[0]) / $($col[0])"
  New-Scene "$t\spot\camera.jpg" 4200 2800 0 (60, 90, 200); $k = @('Gray', 'Blur' | ForEach-Object { $im = Convert-View (Open-Upright "$t\spot\camera.jpg") $_; "$($im.Width)x$($im.Height)"; $im.Dispose() }); Test-That 'views of a camera-size photo keep their size' (@($k | Where-Object { $_ -match '^1(399|400)x93[34]$' }).Count -eq 2) "$k"
  Test-That 'the blurred view keeps light and color' ([Math]::Abs($blur[0] - $col[0]) -lt 2 -and [Math]::Abs($blur[2] - $col[2]) -lt 4) "light $($blur[0]) / $($col[0]), color $($blur[2]) / $($col[2])"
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
  Import-Tool JpegTools; $im = [Drawing.Image]::FromFile("$t\src\A one.jpg"); $im.Save("$t\same.png", [Drawing.Imaging.ImageFormat]::Png); $im.Dispose(); $z = [JpegTools]::Save("$t\same.png", "$t\src\A one.jpg", "$t\same.jpg")
  $d = [CheckTools]::Difference("$t\src\A one.jpg", "$t\same.jpg", [NullString]::Value, $true, 10); Test-That 'saving again keeps color edges of a 4:2:0 JPEG' ($z -match 'sampling 22' -and $d[2] -lt 0.05) "$z, $d"
  $u = & "$s\check-untouched.ps1" -Before "$t\src\A one.jpg" -After "$t\fx\A one.jpg" -Mask "$t\mask\A one.png" -OutsideMask; Test-That 'effects change the background' ($u -like 'CHANGED*')

  'Delivery'
  [void](& "$s\publish.ps1" -From "$t\src" -To "$t\out"); [void](& "$s\publish.ps1" -From "$t\lutprev" -To "$t\out" -Only 'B')
  $old = @(Get-ChildItem "$t\out\previous" -Recurse -File -Filter *.jpg); Test-That 'the earlier version is kept' ($old.Count -eq 1 -and $old[0].Name -eq 'B.jpg' -and (Get-FileHash $old[0].FullName).Hash -eq (Get-FileHash "$t\src\B.jpg").Hash)
  New-Item -ItemType Directory "$t\orig" | Out-Null; Copy-Item "$t\src\B.jpg" "$t\orig"; Test-Throw 'originals are never replaced' { & "$s\publish.ps1" -From "$t\lutprev" -To "$t\orig" -Only B }; Test-That 'and stay in place' ((Get-FileHash "$t\orig\B.jpg").Hash -eq (Get-FileHash "$t\src\B.jpg").Hash)
  New-Item -ItemType Directory "$t\lay\raw" | Out-Null; Copy-Item "$t\src\B.jpg" "$t\lay"; [IO.File]::WriteAllText("$t\lay\B.psd", 'layers'); [IO.File]::WriteAllText("$t\lay\raw\B.done", "MaxSize=0 Psd=True`n")
  [void](& "$s\publish.ps1" -From "$t\lay" -To "$t\lay1"); Test-That 'a PSD is not delivered by default' (-not (Test-Path "$t\lay1\B.psd"))
  [void](& "$s\publish.ps1" -From "$t\lay" -To "$t\lay2" -Psd); Test-That 'a PSD is delivered on request' ((Test-Path "$t\lay2\B.psd") -and (Test-Path "$t\lay2\B.jpg"))
  New-Item -ItemType Directory "$t\lay3" | Out-Null; [IO.File]::WriteAllText("$t\lay3\B.psd", 'mine'); Test-Throw "the user's own PSD is never replaced" { & "$s\publish.ps1" -From "$t\lay" -To "$t\lay3" -Psd }; Test-That 'and stays as it was' ([IO.File]::ReadAllText("$t\lay3\B.psd") -eq 'mine')
  [IO.File]::WriteAllText("$t\lay\raw\B.done", "MaxSize=0`n"); Test-Throw 'a PSD from an earlier render is refused' { & "$s\publish.ps1" -From "$t\lay" -To "$t\lay4" -Psd }
  New-Item -ItemType Directory "$t\fix\raw" | Out-Null; Copy-Item "$t\lutprev\B.jpg" "$t\fix"; [IO.File]::WriteAllText("$t\fix\raw\B.done", "MaxSize=0`n")
  [void](& "$s\publish.ps1" -From "$t\lay" -To "$t\lay2"); Test-That 'a PSD stays when its photo did not change' (Test-Path "$t\lay2\B.psd")
  $o = "$(& "$s\publish.ps1" -From "$t\fix" -To "$t\lay2")"; $q = @(Get-ChildItem "$t\lay2\previous" -Recurse -File -Filter *.psd)
  Test-That 'a PSD that no longer matches moves to previous' (-not (Test-Path "$t\lay2\B.psd") -and $q.Count -eq 1 -and [IO.File]::ReadAllText($q[0].FullName) -eq 'layers' -and $o -match 'B\.psd') $o
  [void](& "$s\publish.ps1" -From "$t\src" -To "$t\lay5" -Only B); [IO.File]::WriteAllText("$t\lay5\B.psd", 'mine'); [void](& "$s\publish.ps1" -From "$t\fix" -To "$t\lay5"); Test-That "but never the user's own PSD" ([IO.File]::ReadAllText("$t\lay5\B.psd") -eq 'mine')
  foreach ($q in 'NoMasks=True Lut=none', 'NoMasks=False Lut=none File=1 SkipMask=Face') { [IO.File]::WriteAllText("$t\fix\raw\B.done", "MaxSize=0 Quality=12 $q`n"); Test-Throw "a test render is not delivered: $q" { & "$s\publish.ps1" -From "$t\fix" -To "$t\lay6" } }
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
    [IO.File]::WriteAllText("$t\half.json", $cfg.Replace('"name":"head",', '"name":"head","amount":0.5,')); [void](& "$s\render.ps1" -Source "$t\src" -Settings "$t\half.json" -Out "$t\half" -Only 'A one' -Photoshop $Photoshop)
    $x = (& $lit half 'A one' $head), (& $lit p 'A one' $head), (& $lit r 'A one' $head); Test-That 'half the amount lights the head less' ($x[0] -gt $x[1] + 0.01 -and $x[0] -lt $x[2] - 0.01) "$x"
    [void](& "$s\render.ps1" -Source "$t\src" -Settings "$t\s.json" -Out "$t\skip" -Only 'A one' -SkipMask head -Photoshop $Photoshop); Test-That 'a skipped mask does nothing' ([Math]::Abs((& $lit skip 'A one' $head) - $x[1]) -lt 0.01)
    # Real renders: the mask on the head changes only its own place.
    $u = "$(& "$s\check-untouched.ps1" -Before "$t\skip\A one.jpg" -After "$t\r\A one.jpg" -Allow '0.28,0.09,0.52,0.55')"; Test-That 'a local change stays inside its box' ($u -like 'UNCHANGED*') $u
    $u = "$(& "$s\check-untouched.ps1" -Before "$t\skip\A one.jpg" -After "$t\r\A one.jpg" -Allow '0.39,0.3,0.41,0.34')"; Test-That 'and is found when the box is too small' ($u -like 'CHANGED*') $u
    Test-That 'no PSD by default' (-not (Get-ChildItem "$t\r", "$t\q" -Filter *.psd))
    [IO.File]::WriteAllText("$t\layers.json", $cfg.Replace('"base":{}', '"base":{"lutStrength":0.5}')); [void](& "$s\render.ps1" -Source "$t\src" -Settings "$t\layers.json" -Out "$t\layers" -Lut "$t\look.cube" -Only 'A one' -MaxSize 600 -Psd -Photoshop $Photoshop)
    $o = Invoke-Photoshop (Connect-Photoshop $Photoshop) "var d = openNew($(ConvertTo-JsPath "$t\layers\A one.psd")); try { var a = []; for (var i = 0; i < d.layers.length; i++) a.push(d.layers[i].name + '=' + Math.round(d.layers[i].opacity) + '=' + d.layers[i].visible); result = a.join('|'); d.flatten(); saveJpeg(d, $(ConvertTo-JsPath "$t\flat.jpg"), 12); } finally { d.close(SaveOptions.DONOTSAVECHANGES); }"
    Test-That 'the PSD has its three layers' ($o -match '^Finished edit without local masks.*=100=false\|LUT.*=50=true\|Edit before the LUT=100=true$') $o
    $u = & "$s\check-untouched.ps1" -Before "$t\layers\A one.jpg" -After "$t\flat.jpg"; Test-That 'the PSD looks like the JPEG' ($u -like 'UNCHANGED*') $u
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
