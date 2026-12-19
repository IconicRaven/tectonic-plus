# Gets the official Pokemon Tectonic into a folder, for the Tectonic+ installer.
# Exit codes: 0 = it's there, 2 = the download needs doing by hand, 1 = something else went wrong.
param([string]$Dest, [string]$Version = "3.4.2", [string]$Link = "https://bit.ly/tectonic_342",
      [string]$Page = "https://www.tectonic-game.com/downloads")
$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"   # Much faster downloads in Windows PowerShell
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

function Get-GameVersion($folder) {
  $file = Join-Path $folder "Plugins\_Settings\GameSettings.rb"
  if (-not (Test-Path $file)) { return "" }
  $m = Select-String -Path $file -Pattern 'GAME_VERSION\s*=\s*"([0-9.]+)"' | Select-Object -First 1
  if ($m) { return $m.Matches[0].Groups[1].Value } else { return "" }
}
function Is-Game($folder) {
  return (Test-Path (Join-Path $folder "Game.exe")) -and (Test-Path (Join-Path $folder "Data\Scripts.rxdata"))
}

if ((Is-Game $Dest) -and ((Get-GameVersion $Dest) -eq $Version)) {
  Write-Host "Pokemon Tectonic $Version is already there."
  exit 0
}

$work = Join-Path $env:TEMP ("tectonic-plus-" + [guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $work | Out-Null
try {
  $zip = $null
  # Already downloaded by hand?
  $downloads = Join-Path $env:USERPROFILE "Downloads"
  $found = Get-ChildItem -Path $downloads -Filter "*ectonic*.zip" -ErrorAction SilentlyContinue | Where-Object { $_.Name -notmatch 'Plus|\+' } | Sort-Object LastWriteTime -Descending | Select-Object -First 1
  if ($found) { $zip = $found.FullName; Write-Host "Using $($found.Name) from Downloads." }

  if (-not $zip) {
    Write-Host "Downloading Pokemon Tectonic $Version (about 1 GB). This can take a while..."
    try {
      $request = [Net.HttpWebRequest]::Create($Link)
      $request.AllowAutoRedirect = $false
      $response = $request.GetResponse(); $target = $response.Headers["Location"]; $response.Close()
      $id = $null
      if ($target -match '/file/d/([A-Za-z0-9_-]+)') { $id = $Matches[1] } elseif ($target -match '[?&]id=([A-Za-z0-9_-]+)') { $id = $Matches[1] }
      if ($id) {
        $zip = Join-Path $work "tectonic.zip"
        Invoke-WebRequest -UseBasicParsing -Uri "https://drive.usercontent.google.com/download?id=$id&export=download&confirm=t" -OutFile $zip
        $stream = [IO.File]::OpenRead($zip); $head = New-Object byte[] 2; [void]$stream.Read($head, 0, 2); $stream.Close()
        if (-not ($head[0] -eq 0x50 -and $head[1] -eq 0x4B)) { $zip = $null }   # A page saying the file is busy, not the zip
      }
    } catch { $zip = $null }
  }
  if (-not $zip) {
    Start-Process $Page
    Write-Host "The automatic download didn't work (Google Drive sometimes limits busy files)."
    exit 2
  }

  Write-Host "Unpacking..."
  $unpacked = Join-Path $work "game"
  Add-Type -AssemblyName System.IO.Compression.FileSystem
  [IO.Compression.ZipFile]::ExtractToDirectory($zip, $unpacked)
  $exe = Get-ChildItem -Path $unpacked -Filter "Game.exe" -Recurse -Depth 3 | Select-Object -First 1
  if (-not $exe -or -not (Is-Game $exe.DirectoryName)) { Write-Host "The download doesn't look like Pokemon Tectonic."; exit 1 }
  $got = Get-GameVersion $exe.DirectoryName
  if ($got -ne $Version) { Write-Host "The download is Tectonic $got, and Tectonic+ needs $Version."; exit 1 }

  Write-Host "Copying the game into place..."
  New-Item -ItemType Directory -Force -Path $Dest | Out-Null
  # Saves and settings that are already there stay as they are
  & robocopy $exe.DirectoryName $Dest /E /XD "Save Game" /NFL /NDL /NJH /NJS /NP | Out-Null
  if ($LASTEXITCODE -ge 8) { Write-Host "Couldn't copy the game into $Dest."; exit 1 }
  exit 0
} catch {
  Write-Host "Error: $($_.Exception.Message)"
  exit 1
} finally {
  Remove-Item -Recurse -Force -Path $work -ErrorAction SilentlyContinue
}
