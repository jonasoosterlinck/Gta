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
  if ($Run.conclusion -ne 'success' -or ([string]$Run.headSha).Length -ne 40) { throw 'Select a successful world data workflow.' }
  if ($Run.headSha -ne $Head) {
    # Reuse the verified V19 data run for runtime-only changes. Never reuse data
    # across changes to geography, assets, generators, or workflow inputs.
    & git merge-base --is-ancestor $Run.headSha $Head
    if ($LASTEXITCODE -ne 0) { throw 'Data run is not an ancestor of this checkout.' }
    $Changed = @(& git diff --name-only "$($Run.headSha)" "$Head")
    if ($LASTEXITCODE -ne 0) { throw 'Could not verify artifact compatibility.' }
    $WrapperOnly = @($Changed | Where-Object { $_ -ne 'unreal/Tools/build_from_github.ps1' }).Count -eq 0
    $RuntimeOnlyFiles = @(
      'unreal/Source/AalstDistrict/DistrictGameMode.cpp',
      'unreal/Source/AalstDistrict/DistrictGameMode.h',
      'unreal/Source/AalstDistrict/DistrictHUD.cpp',
      'unreal/Source/AalstDistrict/DistrictHUD.h',
      'unreal/Source/AalstDistrict/DistrictMenu.cpp',
      'unreal/Source/AalstDistrict/DistrictMenu.h',
      'unreal/Source/AalstDistrict/DistrictPreferences.cpp',
      'unreal/Source/AalstDistrict/DistrictSimulation.cpp',
      'unreal/Source/AalstDistrict/DistrictSimulation.h',
      'unreal/Source/AalstDistrict/DistrictAutomation.cpp',
      'unreal/Source/AalstDistrict/DistrictFacadePalette.h',
      'unreal/Source/AalstDistrict/AalstDistrict.Build.cs',
      'unreal/Config/DefaultGameUserSettings.ini',
      'unreal/Tools/test_menu_streaming.py',
      'unreal/Tools/build_windows.ps1',
      'unreal/Tools/test_windows.ps1',
      'unreal/Tools/build_from_github.ps1',
      'unreal/Reports/V20-menu-performance.md'
    )
    $RuntimeOnly = $Run.headSha -eq '1f58428faa7ff0e593e6717797545ab58cfcbea4' -and @($Changed | Where-Object { $_ -notin $RuntimeOnlyFiles }).Count -eq 0
    if (!$WrapperOnly -and !$RuntimeOnly) { throw 'Data run differs in generator or other non-approved project files. Select an exact matching successful run.' }
    Write-Host "Reusing verified compatible data run $DataRunId (runtime-only changes)." 
  }

  # gh refuses to overwrite paths during extraction. Use fresh staging directories on every run.
  $Stage = Join-Path ([System.IO.Path]::GetTempPath()) ("AalstData-" + [guid]::NewGuid().ToString("N"))
  $WorldStage = Join-Path $Stage 'world'
  $PeopleStage = Join-Path $Stage 'people'
  New-Item -ItemType Directory -Path $WorldStage,$PeopleStage -Force | Out-Null
  try {
    & gh run download $DataRunId --repo jonasoosterlinck/Gta --name Aalst-UE5-world-data --dir "$WorldStage"
    if ($LASTEXITCODE -ne 0) { throw 'Failed to download generated world data.' }
    & gh run download $DataRunId --repo jonasoosterlinck/Gta --name Aalst-UE5-CC0-people-import --dir "$PeopleStage"
    if ($LASTEXITCODE -ne 0) { throw 'Failed to download character data.' }
    $PeopleSource = Join-Path $PeopleStage 'unreal/Data/People'
    if (!(Test-Path (Join-Path $WorldStage 'Content/WorldData/report.json')) -or
        !(Test-Path (Join-Path $WorldStage 'Data/Audio/music_day.wav')) -or
        !(Test-Path (Join-Path $WorldStage 'Data/Surfaces/asphalt.png')) -or
        @(Get-ChildItem $PeopleSource -Filter 'citizen*.glb' -ErrorAction SilentlyContinue).Count -ne 6) {
      throw 'Downloaded artifacts lack expected world, soundtrack, textures or six character files.'
    }
    # Copy only generated build inputs; skip tracked reports and docs/credits.md.
    foreach ($Relative in @('Content/WorldData','Data/Audio','Data/Surfaces')) {
      $Dest = Join-Path $Root $Relative
      New-Item -ItemType Directory -Path $Dest -Force | Out-Null
      Copy-Item -Path (Join-Path (Join-Path $WorldStage $Relative) '*') -Destination $Dest -Recurse -Force
    }
    $PeopleDest = Join-Path $Root 'Data/People'
    New-Item -ItemType Directory -Path $PeopleDest -Force | Out-Null
    Copy-Item -Path (Join-Path $PeopleSource '*') -Destination $PeopleDest -Recurse -Force
    Write-Host 'Generated world and character files prepared.'
  } finally { Remove-Item -LiteralPath $Stage -Recurse -Force -ErrorAction SilentlyContinue }
  & python -m pip install -r "$Root/Tools/requirements.txt"
  if ($LASTEXITCODE -ne 0) { throw 'Python dependency installation failed.' }
  & "$PSScriptRoot/build_windows.ps1" -UE $UE -Configuration $Configuration
} finally { Pop-Location }
