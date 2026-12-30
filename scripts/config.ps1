# The app runs on a 3DS. Windows is only where it gets built.
$projectType = 'Published'
$targets = @{ Windows = 'x64' }
$supportedTargets = 'Windows-x64'
$packages = @{ Windows = 'cia', '3dsx', '3ds', 'zip' }
$projectName = 'FTB'
$repoName = 'ftb'
$appPublisher = 'fosterbarnes'
# The console stores the version as X*10000 + Y*100 + Z, so it has to stay within 5.99.99.
$versionPattern = '[0-5]\.\d{1,2}\.\d{1,2}'
# The updater in the app looks for exactly these names.
$downloads = foreach ($kind in 'cia', '3dsx', '3ds', 'zip') { @{ Target = 'Windows-x64'; Kind = $kind; File = "FTB.$kind" } }
. "$scriptsDir/helpers/readmeHelper.ps1"
