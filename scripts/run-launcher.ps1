<#
.SYNOPSIS
  Builds the XSEmu Core and the launcher, then starts the launcher with the Core as the "XSEmu Core" runner.

.EXAMPLE
  .\scripts\run-launcher.ps1             # build both, then start
  .\scripts\run-launcher.ps1 -NoBuild    # start what is already built
#>
param(
    [switch]$NoBuild,
    [string]$BuildDir = (Join-Path $PSScriptRoot '..\target\launcher-build'),
    [string]$QtDir = (Join-Path $PSScriptRoot '..\target\tooling\Qt\6.8.3\msvc2022_64')
)
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$coreExe = Join-Path $repo 'core\target\release\xsemu-core.exe'
$launcherExe = Join-Path $BuildDir 'XSEmuLauncher.exe'

function Initialize-LauncherBuildEnvironment {
    if ((Get-Command cl.exe -ErrorAction SilentlyContinue) -and (Get-Command cmake.exe -ErrorAction SilentlyContinue)) { return }
    $vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
    $vs = $null
    if (Test-Path $vswhere) {
        # The install must carry both the C++ tools and CMake (with Ninja).
        $vs = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 Microsoft.VisualStudio.Component.VC.CMake.Project -property installationPath |
            Select-Object -First 1
    }
    if (-not $vs) { throw 'No Visual Studio with the C++ tools and CMake found; run from a Developer PowerShell.' }
    & (Join-Path $vs 'Common7\Tools\Launch-VsDevShell.ps1') -VsInstallationPath $vs -Arch amd64 -SkipAutomaticLocation | Out-Null
}

if (-not $NoBuild) {
    Write-Host '== Building the Core' -ForegroundColor Cyan
    Push-Location (Join-Path $repo 'core')
    try { cargo build --release -p xsemu-core; if ($LASTEXITCODE) { throw 'Core build failed' } }
    finally { Pop-Location }

    Write-Host '== Building the launcher' -ForegroundColor Cyan
    Initialize-LauncherBuildEnvironment
    if (-not (Test-Path (Join-Path $BuildDir 'CMakeCache.txt'))) {
        cmake -S (Join-Path $repo 'launcher') -B $BuildDir -G Ninja -DCMAKE_BUILD_TYPE=Release "-DCMAKE_PREFIX_PATH=$QtDir"
        if ($LASTEXITCODE) { throw 'Launcher configure failed' }
    }
    cmake --build $BuildDir; if ($LASTEXITCODE) { throw 'Launcher build failed' }
    & (Join-Path $QtDir 'bin\windeployqt.exe') --no-translations $launcherExe | Out-Null
    if ($LASTEXITCODE) { throw 'windeployqt failed' }
}

foreach ($exe in $coreExe, $launcherExe) {
    if (-not (Test-Path $exe)) { throw "$exe is missing; run without -NoBuild." }
}
$env:XSEMU_EMULATOR = $coreExe
$p = Start-Process -FilePath $launcherExe -PassThru
Write-Host "Started XSEmu Launcher (PID $($p.Id)) with XSEMU_EMULATOR=$coreExe" -ForegroundColor Green
