#requires -Version 7.0
param([Parameter(Position=0)]$Target, [Parameter(ValueFromRemainingArguments)][object[]]$More, [switch]$Clean, [Alias('h')][switch]$Help)
if ($Help) { Write-Host 'build.ps1 [-Clean]  Build FTB (.cia, .3dsx, .3ds and a ZIP) with devkitPro in MSYS2, into publish/build/. -Clean starts over.'; return }
. "$PSScriptRoot/helpers/scriptHelper.ps1"
trap { closeOut $_; break }
. "$PSScriptRoot/helpers/buildHelper.ps1"
$selected = @(selectTargets $PSBoundParameters)
assertBuildTools $selected
syncVersion
Write-Host "=== building $projectName $versionContents ==="
buildApp -Clean:$Clean
$folder = "$buildFolder/windows-x64"
deleteDir $folder
New-Item -ItemType Directory -Path $folder | Out-Null
foreach ($file in '3ds-arm/FTB.cia', '3ds-arm/3ds/FTB/FTB.3dsx', '3ds-arm/FTB.3ds', 'FTB.zip') {
    Copy-Item -LiteralPath "$repoRoot/output/$file" -Destination $folder
    Write-Host "Built publish/build/windows-x64/$(Split-Path -Leaf $file)"
}
closeOut
