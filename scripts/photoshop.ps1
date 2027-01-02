# Finds and drives any installed Photoshop. Dot-source this file: . "$PSScriptRoot\photoshop.ps1"
. "$PSScriptRoot\common.ps1"

function Get-PhotoshopInstall {
  # Newest first, beta versions last. The registry key (for example 200.0) gives the automation name of each version.
  $running = @(Get-Process Photoshop -ErrorAction SilentlyContinue | ForEach-Object { $_.Path })
  $found = foreach ($root in 'HKLM:\SOFTWARE\Adobe\Photoshop', 'HKLM:\SOFTWARE\WOW6432Node\Adobe\Photoshop') {
    if (-not (Test-Path $root)) { continue }
    foreach ($k in Get-ChildItem $root) {
      $dir = (Get-ItemProperty $k.PSPath).ApplicationPath
      if (-not $dir) { continue }
      $exe = Join-Path $dir 'Photoshop.exe'
      if (-not (Test-Path -LiteralPath $exe)) { continue }
      $id = 'Photoshop.Application.' + $k.PSChildName.Split('.')[0]
      if (-not (Test-Path "Registry::HKEY_CLASSES_ROOT\$id")) { $id = 'Photoshop.Application' }
      [pscustomobject]@{
        Name = Split-Path $dir.TrimEnd('\') -Leaf; Version = [version](Get-Item -LiteralPath $exe).VersionInfo.ProductVersion
        Beta = $dir -match 'beta'; Running = $running -contains $exe; ProgId = $id; Path = $exe
      }
    }
  }
  @($found | Sort-Object @{ e = 'Beta' }, @{ e = 'Version'; Descending = $true })
}

function Lock-Photoshop([double]$WaitMinutes = 30) {
  # Two sessions that use Photoshop at once disturb each other: one changes the active document of the other. So each script takes its turn.
  if (-not $global:PhotoSessionLock) { $global:PhotoSessionLock = New-Object Threading.Mutex $false, 'Local\photo-session-edit-photoshop' }
  $wait = { param([int]$ms) try { $global:PhotoSessionLock.WaitOne($ms) } catch [Threading.AbandonedMutexException] { $true } }   # the other session ended without giving it back
  if (& $wait 0) { return }
  Write-Warning "Another session is using Photoshop. Waiting for up to $WaitMinutes minutes."
  if (-not (& $wait ([int]($WaitMinutes * 60000)))) { throw "Another session is still using Photoshop after $WaitMinutes minutes. Try again later, or ask the user." }
}
function Unlock-Photoshop { try { $global:PhotoSessionLock.ReleaseMutex() } catch { } }

function Connect-Photoshop([string]$Name) {
  # Takes the lock. Every script that connects gives it back with Unlock-Photoshop in "finally".
  Lock-Photoshop
  try { Open-Photoshop $Name } catch { Unlock-Photoshop; throw }
}

function Open-Photoshop([string]$Name) {
  # Connects to the version whose name contains $Name, else to one that is already open, else to the newest. Starts it if needed and never closes it.
  $all = Get-PhotoshopInstall
  if (-not $all) { throw 'Photoshop was not found on this computer.' }
  $pick = if ($Name) { $all | Where-Object { $_.Name -like "*$Name*" } | Select-Object -First 1 } else { $all[0] }
  if (-not $pick) { throw "No Photoshop matches '$Name'. Installed: $(($all | ForEach-Object Name) -join ', ')" }
  # Two versions cannot run at the same time: the second one closes itself. An open Photoshop may hold the user's work, so it is never closed here.
  $open = $all | Where-Object Running | Select-Object -First 1
  if ($open -and -not $pick.Running) {
    if ($Name) { throw "$($open.Name) is open, and $($pick.Name) cannot start beside it. Ask the user to close it, or use the open one." }
    Write-Warning "Using $($open.Name), because it is already open. Close it first to use $($pick.Name)."; $pick = $open
  }
  $limit = (Get-Date).AddSeconds(90); $started = $false; $last = ''
  while ((Get-Date) -lt $limit) {
    try {
      $ps = if ($pick.Running -or $started) { try { [Runtime.InteropServices.Marshal]::GetActiveObject($pick.ProgId) } catch { New-Object -ComObject $pick.ProgId } } else { New-Object -ComObject $pick.ProgId }
      # Automation names are sometimes registered to another version, so check what answered.
      $path = [string]$ps.Path
      if ((Split-Path $pick.Path -Parent).TrimEnd('\') -eq $path.TrimEnd('\')) { return $ps }
      $last = "it answered from $path"
    } catch { $last = $_.Exception.Message }
    if (-not $started -and -not $pick.Running) { Start-Process -FilePath $pick.Path; $started = $true }
    Start-Sleep -Seconds 4
  }
  throw "Could not connect to $($pick.Name) ($last). Open it by hand, close any dialog in it, and run this again. Or pass -Photoshop with another installed version: $(($all | ForEach-Object Name) -join ', ')"
}

function ConvertTo-JsPath([string]$Path) { ConvertTo-Json ($Path.Replace('\', '/').Replace('%', '%25')) }

function Invoke-Photoshop($App, [string]$Body) {
  # Runs ExtendScript without dialogs and in pixel units. $Body sets "result". The user's units, dialogs and active document are restored.
  $js = @"
var result = 'OK', oldDialogs = app.displayDialogs, oldUnits = app.preferences.rulerUnits, front = null;
try { front = app.activeDocument; } catch (e) {}
app.displayDialogs = DialogModes.NO; app.preferences.rulerUnits = Units.PIXELS;
function isOpen(path) { var n = new File(path).fsName; for (var i = 0; i < app.documents.length; i++) { try { if (app.documents[i].fullName.fsName == n) return true; } catch (e) {} } return false; }
function openNew(path, options) { if (isOpen(path)) throw 'this file is already open in Photoshop, close it first'; return options ? app.open(new File(path), options) : app.open(new File(path)); }
function saveJpeg(doc, path, quality) { doc.bitsPerChannel = BitsPerChannelType.EIGHT; var o = new JPEGSaveOptions(); o.quality = quality; o.embedColorProfile = true; doc.saveAs(new File(path), o, true, Extension.LOWERCASE); }
try { $Body } catch (e) { result = 'ERROR ' + e; }
try { if (front) app.activeDocument = front; } catch (e) {}
app.preferences.rulerUnits = oldUnits; app.displayDialogs = oldDialogs;
result;
"@
  $r = [string]$App.DoJavaScript($js)
  if ($r -like 'ERROR*') { throw "Photoshop: $($r.Substring(6))" }
  $r
}
