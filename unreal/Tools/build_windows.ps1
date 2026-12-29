param([Parameter(Mandatory=$true)][string]$UE, [string]$Configuration="Development")
$ErrorActionPreference="Stop"
$Root=(Resolve-Path "$PSScriptRoot/..").Path
$Project="$Root/AalstDistrict.uproject"
$Editor="$UE/Engine/Binaries/Win64/UnrealEditor-Cmd.exe"
$UAT="$UE/Engine/Build/BatchFiles/RunUAT.bat"
$UBT="$UE/Engine/Build/BatchFiles/Build.bat"
if (!(Test-Path $Editor)) { throw "Unreal Engine 5.5 not found: $Editor" }
if (!(Test-Path "$Root/Content/WorldData/report.json")) { throw "Run geographic compilation first." }
& $UBT AalstDistrictEditor Win64 Development "-Project=$Project" -WaitMutex
if ($LASTEXITCODE -ne 0) { throw "Editor C++ compilation failed." }
& $Editor $Project "-ExecutePythonScript=$Root/Content/Python/bootstrap.py" -unattended -nop4 -nosplash -nullrhi -log
if ($LASTEXITCODE -ne 0 -or !(Test-Path "$Root/Content/Maps/Aalst.umap")) { throw "Editor bootstrap failed." }
& $UAT BuildCookRun "-project=$Project" -noP4 -platform=Win64 "-clientconfig=$Configuration" -build -cook -stage -pak -archive "-archivedirectory=$Root/Dist" -unattended -utf8output
if ($LASTEXITCODE -ne 0) { throw "Packaging failed." }
$Exe=Get-ChildItem "$Root/Dist" -Recurse -Filter AalstDistrict.exe
if (!$Exe) { throw "No Windows executable produced." }
$Exe | Select-Object FullName,Length
