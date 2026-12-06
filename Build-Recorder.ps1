$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
Set-Location $PSScriptRoot
$root = $PSScriptRoot
$toolRoot = Join-Path $env:LOCALAPPDATA 'StereoPlacementBuildTools'
$ProgressPreference = 'SilentlyContinue'
$deps = Join-Path $root 'build/deps'
New-Item -ItemType Directory -Force $deps | Out-Null
$common = Join-Path $deps 'commonlib'
$vcpkg = Join-Path $deps 'vcpkg'
$log = Join-Path $root ('SBORecorder-Build-' + (Get-Date -Format 'yyyyMMdd-HHmmss-fff') + '-' + $PID + '.log')
Start-Transcript -Path $log
Write-Host "Project: $root"
Write-Host "Build log: $log"
function Invoke-Checked {
    param([string]$Exe, [string[]]$Arguments)
    Write-Host ""
    Write-Host "== $Exe $($Arguments -join ' ') ==" -ForegroundColor Cyan
    # Native stderr is normal for git progress and compiler diagnostics.
    $oldPreference = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        $global:LASTEXITCODE = $null
        & $Exe @Arguments 2>&1 | ForEach-Object { Write-Host $_.ToString() }
        $result = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $oldPreference
    }
    if ($null -eq $result -or $result -ne 0) { throw "$Exe failed with exit code $result" }
}
function Get-PinnedRepo {
    param([string]$Url, [string]$Path, [string]$Revision)
    Write-Host "Preparing dependency: $Path" -ForegroundColor Cyan
    if (-not (Test-Path (Join-Path $Path '.git'))) {
        Invoke-Checked $gitExe @('clone',$Url,$Path)
    } else {
        $status = & $gitExe -C $Path status --porcelain
        if ($LASTEXITCODE -ne 0 -or $status) { throw "Dependency checkout is dirty or inaccessible: $Path" }
    }
    $actual = & $gitExe -C $Path rev-parse HEAD
    if ($LASTEXITCODE -ne 0 -or $actual -ne $Revision) {
        Invoke-Checked $gitExe @('-C',$Path,'fetch','--tags','origin',$Revision)
        Invoke-Checked $gitExe @('-C',$Path,'checkout','--detach',$Revision)
    } else { Write-Host "Reusing pinned checkout: $actual" }
    Invoke-Checked $gitExe @('-C',$Path,'submodule','update','--init','--recursive')
    Invoke-Checked $gitExe @('-C',$Path,'rev-parse','HEAD')
}
# Shared tool bootstrap, reused from Functions/ripple-advanced.
function Get-PortableCMake {
    $cmakeVersion = '3.31.6'
    $cmakeInstallRoot = Join-Path $toolRoot "cmake-$cmakeVersion"
    $cmakeExe = Join-Path $cmakeInstallRoot 'bin\cmake.exe'
    if (Test-Path $cmakeExe) { return $cmakeExe }

    Write-Host "`n== Download portable CMake $cmakeVersion ==" -ForegroundColor Cyan
    New-Item -ItemType Directory -Force -Path $toolRoot | Out-Null
    $downloadZip = Join-Path $env:TEMP "cmake-$cmakeVersion-windows-x86_64.zip"
    $extractRoot = Join-Path $toolRoot "cmake-$cmakeVersion-extract"
    Remove-Item $downloadZip -Force -ErrorAction SilentlyContinue
    Remove-Item $extractRoot -Recurse -Force -ErrorAction SilentlyContinue

    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    Invoke-WebRequest "https://github.com/Kitware/CMake/releases/download/v$cmakeVersion/cmake-$cmakeVersion-windows-x86_64.zip" -OutFile $downloadZip
    Expand-Archive $downloadZip -DestinationPath $extractRoot -Force
    $downloadedCMake = Get-ChildItem $extractRoot -Recurse -Filter cmake.exe -File | Select-Object -First 1
    if (-not $downloadedCMake) { throw 'Portable CMake download completed, but cmake.exe was not found.' }
    $downloadedRoot = Split-Path -Parent (Split-Path -Parent $downloadedCMake.FullName)
    Remove-Item $cmakeInstallRoot -Recurse -Force -ErrorAction SilentlyContinue
    Move-Item $downloadedRoot $cmakeInstallRoot
    Remove-Item $extractRoot -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item $downloadZip -Force -ErrorAction SilentlyContinue
    if (-not (Test-Path $cmakeExe)) { throw "cmake.exe was not found at $cmakeExe" }
    return $cmakeExe
}

function Get-Git {
    foreach ($name in @('git.exe', 'git')) {
        $command = Get-Command $name -ErrorAction SilentlyContinue
        if ($command) { return $command.Source }
    }

    $candidates = @(
        (Join-Path $env:ProgramFiles 'Git\cmd\git.exe'),
        (Join-Path $env:ProgramFiles 'Git\bin\git.exe')
    )
    if (${env:ProgramFiles(x86)}) {
        $candidates += Join-Path ${env:ProgramFiles(x86)} 'Git\cmd\git.exe'
        $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
        if (Test-Path $vswhere) {
            $vsInstall = (& $vswhere -latest -products * -property installationPath 2>$null | Select-Object -First 1)
            if ($vsInstall) {
                $candidates += Join-Path $vsInstall 'Common7\IDE\CommonExtensions\Microsoft\TeamFoundation\Team Explorer\Git\cmd\git.exe'
                $candidates += Join-Path $vsInstall 'Common7\IDE\CommonExtensions\Microsoft\TeamFoundation\Team Explorer\Git\mingw64\bin\git.exe'
            }
        }
    }
    foreach ($candidate in $candidates) {
        if ($candidate -and (Test-Path $candidate)) { return $candidate }
    }

    $gitVersion = '2.56.0.4'
    $gitSha256 = 'e3bf78351fe777fba47ddee5950082f8a98bb0f02604fdc7ba3ee2cb68ffa877'
    $gitRoot = Join-Path $toolRoot "mingit-$gitVersion"
    $gitExe = Join-Path $gitRoot 'cmd\git.exe'
    if (Test-Path $gitExe) { return $gitExe }

    Write-Host "`n== Download portable MinGit $gitVersion ==" -ForegroundColor Cyan
    New-Item -ItemType Directory -Force -Path $toolRoot | Out-Null
    $downloadZip = Join-Path $env:TEMP "MinGit-$gitVersion-64-bit.zip"
    Remove-Item $downloadZip -Force -ErrorAction SilentlyContinue
    Remove-Item $gitRoot -Recurse -Force -ErrorAction SilentlyContinue
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    Invoke-WebRequest "https://github.com/git-for-windows/git-snapshots/releases/download/$gitVersion/MinGit-$gitVersion-64-bit.zip" -OutFile $downloadZip
    $actualHash = (Get-FileHash $downloadZip -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($actualHash -ne $gitSha256) { throw "MinGit SHA-256 mismatch. Expected $gitSha256, got $actualHash" }
    Expand-Archive $downloadZip -DestinationPath $gitRoot -Force
    Remove-Item $downloadZip -Force -ErrorAction SilentlyContinue
    if (-not (Test-Path $gitExe)) {
        $found = Get-ChildItem $gitRoot -Recurse -Filter git.exe -File | Where-Object { $_.FullName -match '\\cmd\\git\.exe$' } | Select-Object -First 1
        if ($found) { $gitExe = $found.FullName }
    }
    if (-not (Test-Path $gitExe)) { throw 'Portable MinGit was extracted, but git.exe was not found.' }
    return $gitExe
}
try {
    Write-Host '== Locate cached build tools ==' -ForegroundColor Cyan
    $gitExe = Get-Git
    $cmake = Get-PortableCMake
    # Make the same tools visible to subprocesses (including vcpkg and CMake).
    $env:PATH = (Split-Path -Parent $cmake) + ';' + (Split-Path -Parent $gitExe) + ';' + $env:PATH
    Write-Host "Using Git: $gitExe"
    Write-Host "Using CMake: $cmake"
    Write-Host "Shared tool cache: $toolRoot"
    Invoke-Checked $cmake @('--version')
    if (-not (Test-Path (Join-Path $root 'CMakeLists.txt'))) { throw 'Incomplete source extraction' }
    Get-PinnedRepo 'https://github.com/alandtse/CommonLibSSE-NG.git' $common '39f9d07a6ffabea8fb559eee87ab7d27cd463e8a'
    Get-PinnedRepo 'https://github.com/microsoft/vcpkg.git' $vcpkg 'ee12231b20c95013c6638d845d04c91559a1d1ff'
    if (-not (Test-Path (Join-Path $vcpkg 'vcpkg.exe'))) {
        Invoke-Checked (Join-Path $vcpkg 'bootstrap-vcpkg.bat') @('-disableMetrics')
    }
    $env:VCPKG_MAX_CONCURRENCY = '2'
    $env:CMAKE_BUILD_PARALLEL_LEVEL = '2'
    # Same build policy as Ripple Advanced.
    $env:MSBUILDDISABLENODEREUSE = '1'
    $env:_CL_ = ($env:_CL_ + ' /MP1').Trim()
    [System.Diagnostics.Process]::GetCurrentProcess().PriorityClass = [System.Diagnostics.ProcessPriorityClass]::Normal
    $msbuildOptions = @('/nr:false','/p:MultiProcessorCompilation=false','/p:CL_MPCount=1','/p:UseMultiToolTask=false')
    $native = Join-Path $root 'build/native'
    $out = Join-Path $root 'out/Recorder'
    Invoke-Checked $cmake @('-S',$root,'-B',$native,'-G','Visual Studio 17 2022','-A','x64',
        "-DCMAKE_TOOLCHAIN_FILE=$vcpkg/scripts/buildsystems/vcpkg.cmake",
        '-DCMAKE_SUPPRESS_REGENERATION=ON','-DVCPKG_TARGET_TRIPLET=x64-windows-static-md',"-DSBO_COMMONLIB_SOURCE=$common")
    Invoke-Checked $cmake (@('--build',$native,'--config','Release','--parallel','2','--') + $msbuildOptions)
    Invoke-Checked $cmake @('--install',$native,'--config','Release','--prefix',$out)
    if (-not (Test-Path (Join-Path $out 'SKSE/Plugins/SBORecorder.dll'))) { throw 'DLL missing after install' }
    if (-not (Test-Path (Join-Path $out 'SKSE/Plugins/SBORecorder/record.enable'))) { throw 'Opt-in marker missing after install' }
    Copy-Item (Join-Path $root 'LICENSE') (Join-Path $out 'LICENSE.txt') -Force
    New-Item -ItemType Directory -Force (Join-Path $out 'LICENSES') | Out-Null
    Copy-Item (Join-Path $root 'LICENSES/*') (Join-Path $out 'LICENSES') -Recurse -Force
    Write-Host '== Package recorder ==' -ForegroundColor Cyan
    Compress-Archive -Path @((Join-Path $out 'SKSE'), (Join-Path $out 'LICENSE.txt'), (Join-Path $out 'LICENSES')) -DestinationPath (Join-Path $root 'out/SBORecorder-0.1.1.zip') -Force
    Write-Host 'Build complete. Recorder ZIP: out/SBORecorder-0.1.1.zip'
} catch {
    Write-Host "BUILD FAILED: $_"
    exit 1
} finally {
    Stop-Transcript
}
