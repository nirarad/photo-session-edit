# Optional background effects: uneven light, haze, light beams. ONLY when the user asked for them. See references/effects.md.
# Works on finished JPEG edits and writes copies. The masks must come from the same pictures (select-subject.ps1).
param(
  [Parameter(Mandatory)][string]$Edits,
  [Parameter(Mandatory)][string]$Masks,
  [Parameter(Mandatory)][string]$Settings,
  [Parameter(Mandatory)][string]$Out,
  [string[]]$Only,
  [switch]$Draft        # quarter-size drafts for trying settings
)
. "$PSScriptRoot\common.ps1"
Import-Tool EffectTools; Import-Tool JpegTools; Import-Tool CheckTools
$Only = Expand-List $Only; $cfg = Read-Json $Settings; $Out = New-Folder $Out
if ((Resolve-Path -LiteralPath $Edits).ProviderPath.TrimEnd('\') -eq $Out.TrimEnd('\')) { throw 'Out must be a new folder.' }
$names = @($cfg.photos.PSObject.Properties | ForEach-Object Name); if ($Only) { $names = @($names | Where-Object { $Only -contains $_ }) }
if (-not $names) { throw 'No photos in the settings file match.' }

function New-Draft([string]$from) {
  $im = [Drawing.Image]::FromFile($from); $t = New-Object Drawing.Bitmap ([int]($im.Width / 4)), ([int]($im.Height / 4)), ([Drawing.Imaging.PixelFormat]::Format24bppRgb)
  $g = [Drawing.Graphics]::FromImage($t); $g.InterpolationMode = 'HighQualityBilinear'; $g.PixelOffsetMode = 'Half'; $g.DrawImage($im, (New-Object Drawing.Rectangle 0, 0, $t.Width, $t.Height), 0, 0, $im.Width, $im.Height, 'Pixel')
  $p = Join-Path ([IO.Path]::GetTempPath()) ('pse_' + [guid]::NewGuid().ToString('N') + '.png'); $t.Save($p); $g.Dispose(); $t.Dispose(); $im.Dispose(); $p
}

foreach ($n in $names) {
  $c = $cfg.photos.$n; $photo = Find-Picture $Edits $n; $mask = Join-Path $Masks "$n.png"; $temp = @()
  if (-not $photo -or -not (Test-Path -LiteralPath $mask)) { throw "$n needs both a photo in $Edits and a mask in $Masks" }
  $photo = (Resolve-Path -LiteralPath $photo).ProviderPath; $mask = (Resolve-Path -LiteralPath $mask).ProviderPath
  try {
    $a = $photo; $m = $mask; if ($Draft) { $a = New-Draft $photo; $m = New-Draft $mask; $temp += $a, $m }
    $e = New-Object EffectTools $a, $m; $r = $e.Aspect
    # The JSON uses fractions of width and height. EffectTools works in photo heights.
    if ($c.groundLine) { $e.Ground = [double[]]@($c.groundLine | ForEach-Object { ([double]$_[0] * $r), [double]$_[1] }) }
    if ($c.light) {
      $pools = [double[]]@($c.light.pools | ForEach-Object { ([double]$_.x * $r), [double]$_.y, ([double]$_.rx * $r), [double]$_.ry, [double](Get-Value $_ 'angle' 0), [double](Get-Value $_ 'strength' 0.9) })
      $min = [double](Get-Value $c.light 'minimum' 0.2); $gk = [double](Get-Value $c.light 'groundKeep' 0.6)
      $e.Light($min, $gk, $pools, 1)
    }
    if ($c.haze) {
      $h = $c.haze; $top = if ($h.top) { [double[]]$h.top }; $bottom = if ($h.bottom) { [double[]]$h.bottom }; $col = if ($h.color) { [double[]]$h.color }
      $e.Haze([double](Get-Value $h 'amount' 0.8), [double](Get-Value $h 'wisps' 1), [double](Get-Value $h 'ground' 1), [double](Get-Value $h 'dim' 0.15), $top, $bottom, $col, [int](Get-Value $h 'seed' 1))
      # A second, softer pass, so the haze is darker where the light is darker.
      if ($c.light) { $e.Light($min, $gk, $pools, 0.35) }
    }
    if ($c.beams) {
      $b = [double[]]@($c.beams | ForEach-Object { $k = Get-Value $_ 'color' @(150, 170, 255); ([double]$_.x * $r), [double]$_.y, [double](Get-Value $_ 'angle' 0), [double](Get-Value $_ 'spread' 7), [double](Get-Value $_ 'length' 0.8), [double](Get-Value $_ 'strength' 0.4), [double]$k[0], [double]$k[1], [double]$k[2] })
      $e.Beams($b, 7)
    }
    if ($Draft) { $e.SavePng((Join-Path $Out "$n.png")); "$n draft" }
    else {
      $png = Join-Path ([IO.Path]::GetTempPath()) ('pse_' + [guid]::NewGuid().ToString('N') + '.png'); $temp += $png; $e.SavePng($png); $jpg = Join-Path $Out "$n.jpg"
      [void][JpegTools]::Save($png, $photo, $jpg)
      $d = [CheckTools]::Difference($photo, $jpg, $mask, $true, 10)
      "$n$(if ($d[0] -lt 1.5 -and $d[2] -lt 0.05) { ': protected area unchanged' } else { ': WARNING, the protected area changed' }) (average $([Math]::Round($d[0], 2)), largest $($d[1]))"
    }
  } finally { $temp | Where-Object { Test-Path -LiteralPath $_ } | ForEach-Object { Remove-Item -LiteralPath $_ } }
}
