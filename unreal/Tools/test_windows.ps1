param([Parameter(Mandatory=$true)][string]$UE)
$ErrorActionPreference="Stop"
$Root=(Resolve-Path "$PSScriptRoot/..").Path
$Editor="$UE/Engine/Binaries/Win64/UnrealEditor-Cmd.exe"
if (!(Test-Path $Editor)) { throw "Unreal 5.5 installation missing." }
$Report="$Root/Saved/Automation/$(Get-Date -Format yyyyMMdd-HHmmss)"
& $Editor "$Root/AalstDistrict.uproject" -unattended -nop4 -nosplash -nullrhi '-ExecCmds=Automation RunTests Aalst.Data' '-TestExit=Automation Test Queue Empty' "-ReportExportPath=$Report" -log
if ($LASTEXITCODE -ne 0) { throw "UE automation test exited with $LASTEXITCODE" }
if (!(Test-Path "$Report/index.json")) { throw "No UE automation report." }
$r=Get-Content "$Report/index.json" -Raw | ConvertFrom-Json
if ($r.failed -gt 0 -or $r.succeeded -lt 1) { throw "UE data automation failed or no tests ran." }
Write-Host "UE automation report: $Report/index.json"
