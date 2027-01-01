# Everything the scripts need to know about this app. It runs on a 3DS. Windows is only where it gets built.
$projectName = 'FTB'
$repoName = 'ftb'
$appPublisher = 'fosterbarnes'
$projectType = 'Published'
$architectures = @('3ds')
# The updater in the app looks for exactly these names.
$downloads = @{ '3ds' = 'FTB.cia', 'FTB.3dsx', 'FTB.3ds', 'FTB.zip' }

# --- How the app is compiled

# devkitPro lives inside MSYS2. Its login shell sets DEVKITPRO, DEVKITARM and the tool PATH.
$msysRoot = 'C:/msys64'
$tex3ds = "$msysRoot/opt/devkitpro/tools/bin/tex3ds.exe"

# Runs a bash command in an MSYS2 login shell at the repo root.
function invokeMsys {
    param([Parameter(Mandatory)][string]$Command, [Parameter(Mandatory)][string]$Name)
    if (!(Test-Path -LiteralPath "$msysRoot/usr/bin/env.exe")) { throw "MSYS2 not found at $msysRoot." }
    runNativeCommand "$msysRoot/usr/bin/env.exe" @('MSYSTEM=MSYS', 'CHERE_INVOKING=1', '/usr/bin/bash', '-lc', $Command) $Name
}

# Builds everything into output/. Never with make -j: buildtools/make_base does not order screen.c
# after its generated shader header. makerom's "will not be encrypted" warning is normal, because homebrew never
# has Nintendo's key.
function buildApp([switch]$Clean) {
    # The console stores the version as X*10000 + Y*100 + Z.
    if ($appVersion -notmatch '^[0-5]\.\d{1,2}\.\d{1,2}$') { throw "A 3DS can't store version $appVersion. The highest is 5.99.99, so run bump.ps1 minor or major." }
    invokeMsys ('missing=; for t in make picasso 3dsxtool xxd zip makerom bannertool; do command -v $t >/dev/null || missing="$missing $t"; done; ' +
        '[ -x "$DEVKITARM/bin/arm-none-eabi-gcc" ] || missing="$missing arm-none-eabi-gcc"; ' +
        '[ -z "$missing" ] || { echo "Missing build tools:$missing" >&2; exit 127; }') 'Build tool check'
    if ($Clean) { invokeMsys 'make clean' 'make clean' | Out-Host }
    $log = @(invokeMsys "set -o pipefail; make 2>&1 | { grep -v '^\[NCCH WARNING\] NCCH AES Key could not be loaded' || true; }" 'make')
    $log | Out-Host
    assertCiaTitleVersion "$repoRoot/output/3ds-arm/FTB.cia"
    $warnings = @($log -match '\bwarning:')
    if ($warnings) { throw "The build has $($warnings.Count) compiler warnings. FTB builds with none." }
}

# Releases never reuse files from an older build.
function buildReleaseApp($Architecture, $Folder) {
    buildApp -Clean
    New-Item -ItemType Directory -Path $Folder -Force | Out-Null
    foreach ($file in '3ds-arm/FTB.cia', '3ds-arm/3ds/FTB/FTB.3dsx', '3ds-arm/FTB.3ds', 'FTB.zip') {
        Copy-Item -LiteralPath "$repoRoot/output/$file" -Destination $Folder
    }
}

# What check.ps1 does. There are no automated tests: the app itself needs a console.
function checkApp { buildApp -Clean }

# Throws unless the CIA's ticket and TMD title versions equal the packed VERSION. makerom
# 0.19.0 drops the minor bits of -ver (Project_CTR #169): v0.0.16 shipped as title version 0 and
# the 3DS refused it as a downgrade.
function assertCiaTitleVersion {
    param([Parameter(Mandatory)][string]$LiteralPath)
    [int[]]$parts = $appVersion.Split('.')
    $expected = $parts[0] * 10000 + $parts[1] * 100 + $parts[2]
    $bytes = [IO.File]::ReadAllBytes($LiteralPath)
    # Header u32s at 0/8/12: header, cert chain and ticket sizes; sections follow 64-byte aligned.
    $sizes = 0, 8, 12 | ForEach-Object { [long][Math]::Ceiling([BitConverter]::ToUInt32($bytes, $_) / 64) * 64 }
    $ticket = $sizes[0] + $sizes[1]
    $tmd = $ticket + $sizes[2]
    # Signed blobs start with a big-endian type 0x1000X (RSA-4096, RSA-2048, ECDSA), then the
    # signature and padding; the version field is a big-endian u16 in the body after that.
    $readVersion = {
        param([long]$Blob, [int]$Field)
        $at = $Blob + 4 + @{ 3 = 0x23C; 4 = 0x13C; 5 = 0x7C }[[int]$bytes[$Blob + 3]] + $Field
        ($bytes[$at] -shl 8) -bor $bytes[$at + 1]
    }
    $ticketVersion = & $readVersion $ticket 0xA6
    $tmdVersion = & $readVersion $tmd 0x9C
    if ($ticketVersion -ne $expected -or $tmdVersion -ne $expected) {
        throw "$LiteralPath has title version ticket $ticketVersion / TMD $tmdVersion, expected $expected " +
            "for $($parts -join '.'). Use makerom 0.18.4; 0.19.0 drops the minor bits (Project_CTR #169)."
    }
}
