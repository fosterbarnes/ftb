#requires -Version 7.0
param(
    [Parameter(Position=0)]$Target,
    [Parameter(ValueFromRemainingArguments)][object[]]$More,
    [switch]$RefreshReadme, [Alias('h')][switch]$Help
)
if ($Help) { Write-Host 'check.ps1  Clean build that has to finish without compiler warnings, and a check of the version inside the CIA. Add -RefreshReadme to update the download links.'; return }
. "$PSScriptRoot/helpers/scriptHelper.ps1"
trap { closeOut $_; break }
. "$PSScriptRoot/helpers/buildHelper.ps1"
$selected = @(selectTargets $PSBoundParameters)
assertBuildTools $selected
assertVersion
buildApp -Clean
checkDownloadLinks -Refresh:$RefreshReadme
Write-Host "$projectName $versionContents checks complete. There are no automated tests; the app itself needs a console."
closeOut
