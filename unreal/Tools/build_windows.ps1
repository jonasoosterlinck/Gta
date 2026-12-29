param([Parameter(Mandatory=$true)][string]$UE, [string]$Configuration="Development")
$ErrorActionPreference="Stop"
if ($Configuration -ne "Development") { throw "Use Development for the required runtime QA and logs." }
$Root=(Resolve-Path "$PSScriptRoot/..").Path
$Project="$Root/AalstDistrict.uproject"
$Editor="$UE/Engine/Binaries/Win64/UnrealEditor-Cmd.exe"
$UAT="$UE/Engine/Build/BatchFiles/RunUAT.bat"
$UBT="$UE/Engine/Build/BatchFiles/Build.bat"
if (!(Test-Path $Editor)) { throw "Unreal Engine 5.5 not found: $Editor" }
if (!(Test-Path "$Root/Content/WorldData/report.json")) { throw "Run geographic compilation first." }
if (!(Test-Path "$Root/Content/WorldData/drive-qa.json")) { throw "Run prepare_drive_qa.py first." }
if (!(Test-Path "$Root/Content/WorldData/simulation.json")) { throw "Run prepare_simulation.py first." }
if (!(Test-Path "$Root/Data/Audio/music_day.wav")) { throw "Music WAV not prepared. Run prepare_music.py or download matching world CI artifact." }
if (@(Get-ChildItem "$Root/Data/People" -Filter "citizen*.glb" -ErrorAction SilentlyContinue).Count -ne 6) { throw "Extract the six original CC0 character GLBs from CI into unreal/Data/People." }
Push-Location (Split-Path $Root -Parent)
try {
  python unreal/Tools/test_menu_streaming.py
  if ($LASTEXITCODE -ne 0) { throw 'Menu and spatial indexing preflight failed.' }
  python unreal/Tools/make_audio.py
  if ($LASTEXITCODE -ne 0) { throw "Audio generation failed." }
  if (!(Test-Path "$Root/Data/Surfaces/asphalt.png")) {
    python unreal/Tools/make_surfaces.py
    if ($LASTEXITCODE -ne 0) { throw "Surface generation failed." }
  }
} finally { Pop-Location }
& $UBT AalstDistrictEditor Win64 Development "-Project=$Project" -WaitMutex
if ($LASTEXITCODE -ne 0) {
  $CompilerLog=Join-Path $env:LOCALAPPDATA 'UnrealBuildTool/Log.txt'
  if (Test-Path $CompilerLog) { Select-String -Path $CompilerLog -Pattern 'error C\d+|fatal error|error:' -Context 1,2 | Select-Object -Last 40 | Out-Host }
  throw "Editor C++ compilation failed. See $CompilerLog."
}
$BootstrapMarker="$Root/Saved/aalst-bootstrap-success.json"
$BootstrapLog="$Root/Saved/Logs/AalstBootstrap.log"
New-Item -ItemType Directory -Path "$Root/Saved/Logs" -Force | Out-Null
if (Test-Path $BootstrapMarker) { Remove-Item -LiteralPath $BootstrapMarker -Force }
# Material compilation and asset import need a real RHI; keep NullRHI only for headless tests.
& $Editor $Project "-ExecutePythonScript=$Root/Content/Python/bootstrap.py" -unattended -nop4 -nosplash -log "-abslog=$BootstrapLog"
if ($LASTEXITCODE -ne 0 -or !(Test-Path $BootstrapMarker) -or !(Test-Path "$Root/Content/Maps/Aalst.umap") -or !(Test-Path "$Root/Content/WorldData/people-catalog.json")) {
  if (Test-Path $BootstrapLog) { Select-String -Path $BootstrapLog -Pattern 'LogPython: Error|Traceback|RuntimeError|Fatal error' -Context 1,3 | Select-Object -Last 50 | Out-Host }
  throw "Editor bootstrap failed. See $BootstrapLog."
}
& "$PSScriptRoot/test_windows.ps1" -UE $UE
$Stamp=Get-Date -Format "yyyyMMdd-HHmmss"
$Output="$Root/Dist/$Stamp"
New-Item -ItemType Directory -Path $Output -Force | Out-Null
& $UAT BuildCookRun "-project=$Project" -noP4 -platform=Win64 "-clientconfig=$Configuration" -build -cook -stage -pak -prereqs -archive "-archivedirectory=$Output" -unattended -utf8output
if ($LASTEXITCODE -ne 0) { throw "Packaging failed." }
$Exe=Get-ChildItem $Output -Recurse -Filter AalstDistrict.exe
if (!$Exe) { throw "No Windows executable produced." }
$Exe | Select-Object FullName,Length

$Launcher=$Exe | Sort-Object { $_.FullName.Length } | Select-Object -First 1
$Game=Get-ChildItem $Output -Recurse -Filter "AalstDistrict*.exe" | Where-Object { $_.FullName -match "[\\/]Binaries[\\/]Win64[\\/]" } | Select-Object -First 1
if (!$Game) { throw "Packaged game binary not found (only the launcher may exist)." }
# Runtime reads custom ADW/JSON files via FFileHelper; require physical staged inputs.
$PackagedProject=$Game.Directory.Parent.Parent.FullName
$PackagedData=Join-Path $PackagedProject 'Content/WorldData'
$SourceData=Join-Path $Root 'Content/WorldData'
$Tiles=@(Get-ChildItem -LiteralPath $PackagedData -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '^\d{2}_\d{2}\.adw$' })
if ($Tiles.Count -ne 1444) { throw "Incomplete packaged world: $($Tiles.Count)/1444 ADW tiles in $PackagedData. Check DefaultGame.ini staging." }
foreach ($Name in @('simulation.json','people-catalog.json','routes.json','drive-qa.json','report.json','car.adw','sedan.adw','suv.adw','van.adw')) {
  $PackagedFile=Join-Path $PackagedData $Name
  $SourceFile=Join-Path $SourceData $Name
  if (!(Test-Path $PackagedFile) -or !(Test-Path $SourceFile) -or
      (Get-FileHash $PackagedFile -Algorithm SHA256).Hash -ne (Get-FileHash $SourceFile -Algorithm SHA256).Hash) {
    throw "Packaged world file missing or differs from source: $Name"
  }
}
Write-Host "Packaged world confirmed: 1444 tiles and nine verified runtime files."

$LogDir="$Output/QA"
New-Item -ItemType Directory -Path $LogDir -Force | Out-Null
$SmokeLog="$LogDir/smoke.log"
$DriveLog="$LogDir/drive.log"
$Process=Start-Process -FilePath $Game.FullName -WorkingDirectory $Game.Directory.FullName -ArgumentList "-AalstSmoke -nullrhi -unattended -log -abslog=`"$SmokeLog`"" -PassThru
if (!$Process.WaitForExit(120000)) { $Process.Kill(); throw "Packaged smoke test timed out." }
if ($Process.ExitCode -ne 0) { throw "Packaged smoke test failed: $($Process.ExitCode)" }
if (!(Test-Path $SmokeLog) -or !(Select-String -Path $SmokeLog -SimpleMatch "AALST SMOKE PASS" -Quiet)) { throw "Missing explicit smoke test PASS marker." }
Write-Host "Packaged executable completed the Aalst runtime smoke test."
if (!(Test-Path "$Root/Content/WorldData/drive-qa.json")) { throw "Required measured drive QA scenarios not generated." }
$Drive=Start-Process -FilePath $Game.FullName -WorkingDirectory $Game.Directory.FullName -ArgumentList "-AalstDriveQA -nullrhi -unattended -log -abslog=`"$DriveLog`"" -PassThru
if (!$Drive.WaitForExit(900000)) { $Drive.Kill(); throw "Measured drive QA timed out." }
if ($Drive.ExitCode -ne 0) { throw "Measured curb/bump/grass/slope/transition/bridge QA failed: $($Drive.ExitCode)" }
Write-Host "Measured drive QA exited successfully."

if (!(Test-Path $DriveLog) -or !(Select-String -Path $DriveLog -SimpleMatch "AALST DRIVE QA: 24/24 passed" -Quiet)) {
  if (Test-Path $DriveLog) { Get-Content -LiteralPath $DriveLog -Tail 100 | Out-Host }
  throw "Missing explicit 24/24 drive QA marker. See $DriveLog. The EXE exists but drive QA is not verified."
}
$Files=Get-ChildItem $Output -Recurse -File
$Manifest=[ordered]@{
  packaged_bytes=($Files | Measure-Object Length -Sum).Sum
  executable=$Launcher.FullName.Substring($Output.Length+1)
  tested_binary=$Game.FullName.Substring($Output.Length+1)
  executable_sha256=(Get-FileHash $Launcher.FullName -Algorithm SHA256).Hash
  editor_automation="PASS"
  packaged_smoke="PASS"
  packaged_drive_qa="24/24 PASS"
  visual_render_test="NOT RUN (NullRHI)"
  measured_ram_vram="NOT RUN"
}
$Manifest | ConvertTo-Json | Set-Content "$Output/build-manifest.json" -Encoding UTF8
Write-Host "Verified package: $Output"
Write-Host "Keep all packaged files together; launch $($Launcher.FullName)."
