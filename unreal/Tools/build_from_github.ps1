# Run from a clone of pc-v12-unreal on a Windows machine with licensed UE 5.5.
param([string]$UE = "", [long]$DataRunId = 0, [string]$Configuration = "Development")
$ErrorActionPreference = 'Stop'
$Root = (Resolve-Path "$PSScriptRoot/..").Path
$Repo = (Resolve-Path "$Root/..").Path
if ($env:OS -ne 'Windows_NT') { throw 'This script requires Windows x64.' }
if (!$UE) {
  $Candidates = @($env:UE_55_PATH, "$env:ProgramFiles/Epic Games/UE_5.5") | Where-Object { $_ -and (Test-Path "$_/Engine/Binaries/Win64/UnrealEditor-Cmd.exe") }
  $UE = $Candidates | Select-Object -First 1
}
if (!$UE -or !(Test-Path "$UE/Engine/Binaries/Win64/UnrealEditor-Cmd.exe")) {
  throw 'Install Unreal Engine 5.5 in the Epic Games Launcher, or pass -UE with its installed directory.'
}
$VSWhere = "${env:ProgramFiles(x86)}/Microsoft Visual Studio/Installer/vswhere.exe"
if (!(Test-Path $VSWhere)) { throw 'Install Visual Studio 2022 and the Game development with C++ workload, including the Windows SDK.' }
$VS = & $VSWhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if (!$VS) { throw 'No Visual Studio C++ x64 compiler detected.' }
foreach ($Tool in @('git','gh','python')) { if (!(Get-Command $Tool -ErrorAction SilentlyContinue)) { throw "Install $Tool, then reopen PowerShell." } }
& gh auth status --hostname github.com
if ($LASTEXITCODE -ne 0) { throw 'Run gh auth login first using your own GitHub account.' }
Push-Location $Repo
try {
  $Head = (& git rev-parse HEAD).Trim()
  if ($LASTEXITCODE -ne 0 -or $Head.Length -ne 40) { throw 'Run from a Git clone, not a source ZIP.' }
  if (!$DataRunId) {
    $Runs = & gh run list --repo jonasoosterlinck/Gta --branch pc-v12-unreal --workflow unreal-world.yml --status success --limit 50 --json databaseId,headSha
    if ($LASTEXITCODE -ne 0) { throw 'Could not list builds.' }
    $Match = ($Runs | ConvertFrom-Json) | Where-Object { $_.headSha -eq $Head } | Select-Object -First 1
    if (!$Match) { throw "No successful data workflow matches your commit $Head. Wait for the workflow or check out its exact commit." }
    $DataRunId = $Match.databaseId
  }
  $Info = & gh run view $DataRunId --repo jonasoosterlinck/Gta --json headSha,conclusion
  if ($LASTEXITCODE -ne 0) { throw 'Could not verify the selected data workflow.' }
  $Run = $Info | ConvertFrom-Json
  if ($Run.headSha -ne $Head -or $Run.conclusion -ne 'success') { throw 'Data artifact must match this exact successful source commit.' }
  & gh run download $DataRunId --repo jonasoosterlinck/Gta --name Aalst-UE5-world-data --dir "$Root"
  if ($LASTEXITCODE -ne 0) { throw 'Failed to download generated world data.' }
  & gh run download $DataRunId --repo jonasoosterlinck/Gta --name Aalst-UE5-CC0-people-import --dir "$Repo"
  if ($LASTEXITCODE -ne 0) { throw 'Failed to download character data.' }
  & python -m pip install -r "$Root/Tools/requirements.txt"
  if ($LASTEXITCODE -ne 0) { throw 'Python dependency installation failed.' }
  & "$PSScriptRoot/build_windows.ps1" -UE $UE -Configuration $Configuration
} finally { Pop-Location }
