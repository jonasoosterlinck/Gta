param([Parameter(Mandatory=$true)][string]$UE, [string]$Configuration="Development")
$ErrorActionPreference="Stop"
$Root=(Resolve-Path "$PSScriptRoot/..").Path
$Project="$Root/AalstDistrict.uproject"
$Editor="$UE/Engine/Binaries/Win64/UnrealEditor-Cmd.exe"
$UAT="$UE/Engine/Build/BatchFiles/RunUAT.bat"
$UBT="$UE/Engine/Build/BatchFiles/Build.bat"
if (!(Test-Path $Editor)) { throw "Unreal Engine 5.5 not found: $Editor" }
if (!(Test-Path "$Root/Content/WorldData/report.json")) { throw "Run geographic compilation first." }
if (!(Test-Path "$Root/Content/WorldData/drive-qa.json")) { throw "Run prepare_drive_qa.py first." }
if (!(Test-Path "$Root/Content/WorldData/simulation.json")) { throw "Run prepare_simulation.py first." }
if (@(Get-ChildItem "$Root/Data/People" -Filter "citizen*.glb" -ErrorAction SilentlyContinue).Count -ne 6) { throw "Extract the six original CC0 character GLBs from CI into unreal/Data/People." }
Push-Location (Split-Path $Root -Parent)
try {
  python unreal/Tools/make_audio.py
  if ($LASTEXITCODE -ne 0) { throw "Audio generation failed." }
  python unreal/Tools/make_surfaces.py
  if ($LASTEXITCODE -ne 0) { throw "Surface generation failed." }
} finally { Pop-Location }
& $UBT AalstDistrictEditor Win64 Development "-Project=$Project" -WaitMutex
if ($LASTEXITCODE -ne 0) { throw "Editor C++ compilation failed." }
& $Editor $Project "-ExecutePythonScript=$Root/Content/Python/bootstrap.py" -unattended -nop4 -nosplash -nullrhi -log
if ($LASTEXITCODE -ne 0 -or !(Test-Path "$Root/Content/Maps/Aalst.umap") -or !(Test-Path "$Root/Content/WorldData/people-catalog.json")) { throw "Editor bootstrap failed." }
& "$PSScriptRoot/test_windows.ps1" -UE $UE
& $UAT BuildCookRun "-project=$Project" -noP4 -platform=Win64 "-clientconfig=$Configuration" -build -cook -stage -pak -archive "-archivedirectory=$Root/Dist" -unattended -utf8output
if ($LASTEXITCODE -ne 0) { throw "Packaging failed." }
$Exe=Get-ChildItem "$Root/Dist" -Recurse -Filter AalstDistrict.exe
if (!$Exe) { throw "No Windows executable produced." }
$Exe | Select-Object FullName,Length

$Game=$Exe | Sort-Object { $_.FullName.Length } | Select-Object -First 1
$Process=Start-Process -FilePath $Game.FullName -ArgumentList "-AalstSmoke -nullrhi -unattended -log" -PassThru
if (!$Process.WaitForExit(120000)) { $Process.Kill(); throw "Packaged smoke test timed out." }
if ($Process.ExitCode -ne 0) { throw "Packaged smoke test failed: $($Process.ExitCode)" }
Write-Host "Packaged executable completed the Aalst runtime smoke test."
if (!(Test-Path "$Root/Content/WorldData/drive-qa.json")) { throw "Required measured drive QA scenarios not generated." }
$Drive=Start-Process -FilePath $Game.FullName -ArgumentList "-AalstDriveQA -nullrhi -unattended -log" -PassThru
if (!$Drive.WaitForExit(900000)) { $Drive.Kill(); throw "Measured drive QA timed out." }
if ($Drive.ExitCode -ne 0) { throw "Measured curb/bump/grass/slope/transition/bridge QA failed: $($Drive.ExitCode)" }
Write-Host "Measured drive QA exited successfully."
