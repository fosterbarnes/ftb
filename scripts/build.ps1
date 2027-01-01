#requires -Version 7.0
# This one is FTB's own, because a full build takes a while and most changes don't need one.
param([switch]$Clean, [Alias('h')][switch]$Help)
if ($Help) { Write-Host 'build.ps1 [-Clean]: builds FTB into output/. It only compiles what changed. -Clean starts over, as pack.ps1 always does.'; return }
. "$PSScriptRoot/core/scriptHelper.ps1"
trap { closeOut $_; break }
Write-Host "=== building $projectName $appVersion ==="
buildApp -Clean:$Clean
closeOut
