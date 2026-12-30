#requires -Version 7.0
param(
    [Parameter(Position=0)]$Target,
    [Parameter(ValueFromRemainingArguments)][object[]]$More,
    [Alias('h')][switch]$Help
)
if ($Help) { Write-Host 'pack.ps1 [targets separated by spaces]  Build and package in publish/. Default is native. Examples: x64 arm64, Windows, Linux-x64, all.'; return }
. "$PSScriptRoot/helpers/scriptHelper.ps1"
trap { closeOut $_; break }
. "$PSScriptRoot/helpers/buildHelper.ps1"
. "$PSScriptRoot/helpers/packageHelper.ps1"

function packTarget($Id, $Stage, $Assets) {
    $folder = "$buildFolder/$($Id.ToLowerInvariant())"
    foreach ($asset in $Assets) {
        $path = "$Stage/$($asset.File)"
        Copy-Item -LiteralPath "$folder/$($asset.File)" -Destination $path
    }
}

$selected = @(selectTargets $PSBoundParameters)
assertDownloads
assertBuildTools $selected -Packaging
$local = @($selected | Where-Object { $_ -like "$(getHostPlatform)-*" })
if ($local.Count) {
    # Releases never reuse files from an older build.
    & "$PSScriptRoot/build.ps1" @local -Clean
} else { syncVersion }
foreach ($id in $selected) {
    $assets = @($downloads | Where-Object Target -eq $id)
    $stage = (New-Item -ItemType Directory -Path "$publishFolder/.pack-$([guid]::NewGuid())" -Force).FullName
    $complete = $false
    try {
        if ($id -in $local) { packTarget $id $stage $assets }
        else { invokeRemoteTargets @($id) pack $stage }
        installPackagesFromStage $stage $assets
        $complete = $true
    } finally {
        if (!$complete -and (Test-Path -LiteralPath "$stage/previous") -and (Get-ChildItem -LiteralPath "$stage/previous" -File)) {
            Write-Warning "Previous files retained under $stage/previous after rollback failure."
        } else { deleteDir $stage }
    }
}
closeOut
