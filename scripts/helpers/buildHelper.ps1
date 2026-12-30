# devkitPro lives inside MSYS2. Its login shell sets DEVKITPRO, DEVKITARM and the tool PATH.
$msysRoot = 'C:/msys64'
$tex3ds = "$msysRoot/opt/devkitpro/tools/bin/tex3ds.exe"

# Runs a bash command in an MSYS2 login shell at the repo root.
function invokeMsys {
    param([Parameter(Mandatory)][string]$Command, [Parameter(Mandatory)][string]$Name)
    if (-not (Test-Path -LiteralPath "$msysRoot/usr/bin/env.exe")) { throw "MSYS2 not found at $msysRoot." }
    runNativeCommand "$msysRoot/usr/bin/env.exe" @('MSYSTEM=MSYS', 'CHERE_INVOKING=1', '/usr/bin/bash', '-lc', $Command) $Name
}

function assertProjectTools {
    param($architectures)
    # The Makefile finds the compiler through DEVKITARM, so it is checked by path, not PATH.
    invokeMsys ('missing=; for t in make picasso 3dsxtool xxd zip makerom bannertool; do command -v $t >/dev/null || missing="$missing $t"; done; ' +
        '[ -x "$DEVKITARM/bin/arm-none-eabi-gcc" ] || missing="$missing arm-none-eabi-gcc"; ' +
        '[ -z "$missing" ] || { echo "Missing build tools:$missing" >&2; exit 127; }') 'Build tool check'
}

# Builds everything into output/. Never with make -j: buildtools/make_base does not order screen.c after its
# generated shader header. makerom's "will not be encrypted" warning is normal, because homebrew never has
# Nintendo's key.
function buildApp {
    param([switch]$Clean)
    if ($Clean) { invokeMsys 'make clean' 'make clean' | Out-Host }
    $log = @(invokeMsys "set -o pipefail; make 2>&1 | { grep -v '^\[NCCH WARNING\] NCCH AES Key could not be loaded' || true; }" 'make')
    $log | Out-Host
    assertCiaTitleVersion "$repoRoot/output/3ds-arm/FTB.cia"
    $warnings = @($log -match '\bwarning:')
    if ($warnings) { throw "The build has $($warnings.Count) compiler warnings. FTB builds with none." }
}

# Throws unless the CIA's ticket and TMD title versions equal the packed VERSION. makerom
# 0.19.0 drops the minor bits of -ver (Project_CTR #169): v0.0.16 shipped as title version 0 and
# the 3DS refused it as a downgrade.
function assertCiaTitleVersion {
    param([Parameter(Mandatory)][string]$LiteralPath)
    [int[]]$parts = $versionContents.Split('.')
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

function localArchitectures($Selected) {
    foreach ($id in $Selected) {
        if ($id.StartsWith("$(getHostPlatform)-")) { $id.Split('-')[1] }
    }
}

# A private helper may run the same scripts on another OS. It must throw on failure.
function invokeRemoteTargets($Selected, $Action, $Destination) {
    $remote = @($Selected | Where-Object { !$_.StartsWith("$(getHostPlatform)-") })
    if (!$remote.Count) { return }
    $helper = "$scriptsDir/remoteHelper.ps1"
    if (!(Test-Path -LiteralPath $helper -PathType Leaf)) {
        throw "No builder for $($remote -join ' '). Run on the target OS or supply scripts/remoteHelper.ps1."
    }
    $options = @{}
    if ($Destination) { $options.Destination = $Destination }
    & $helper -Action $Action -Targets $remote @options | Out-Host
    if (!$?) { throw "Private builder failed during $Action." }
}

function getInnoSetup {
    $iscc = (Get-Command ISCC.exe -ErrorAction SilentlyContinue)?.Source ?? "${env:ProgramFiles(x86)}/Inno Setup 6/ISCC.exe"
    if (-not (Test-Path -LiteralPath $iscc)) { throw 'Inno Setup 6 was not found. Get it from https://jrsoftware.org/isdl.php' }
    $iscc
}

function assertBuildTools {
    param([string[]]$Selected = $configuredTargets, [switch]$Packaging)
    invokeRemoteTargets $Selected ($Packaging ? 'planPack' : 'plan')
    $architectures = @(localArchitectures $Selected)
    if (!$architectures.Count) { return }
    if ($IsMacOS) { Get-Command lipo,codesign -ErrorAction Stop | Out-Null }
    if ($Packaging) {
        if ($IsWindows) {
            if ('installer' -in $packages.Windows) { getInnoSetup | Out-Null }
        }
        elseif ($IsMacOS) {
            if ('zip' -in $packages.macOS) { Get-Command ditto -ErrorAction Stop | Out-Null }
            if ('dmg' -in $packages.macOS) { Get-Command hdiutil -ErrorAction Stop | Out-Null }
        }
        else { Get-Command tar -ErrorAction Stop | Out-Null }
    }
    assertProjectTools $architectures
}
