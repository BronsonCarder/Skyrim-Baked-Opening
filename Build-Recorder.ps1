$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
Set-Location $PSScriptRoot
$root = $PSScriptRoot
$deps = Join-Path $root 'build/deps'
New-Item -ItemType Directory -Force $deps | Out-Null
$common = Join-Path $deps 'commonlib'
$vcpkg = Join-Path $deps 'vcpkg'
$log = Join-Path $root ('build/SBORecorder-Build-' + (Get-Date -Format 'yyyyMMdd-HHmmss-fff') + '-' + $PID + '.log')
Start-Transcript -Path $log
Write-Host "Project: $root"
Write-Host "Build log: $log"
function Invoke-Checked {
    param([string]$Exe, [string[]]$Arguments)
    # Native stderr is normal for git progress and compiler diagnostics.
    $oldPreference = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        & $Exe @Arguments 2>&1 | ForEach-Object { Write-Host $_ }
        $result = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $oldPreference
    }
    if ($result -ne 0) { throw "$Exe failed with exit code $result" }
}
function Get-PinnedRepo {
    param([string]$Url, [string]$Path, [string]$Revision)
    if (-not (Test-Path (Join-Path $Path '.git'))) {
        Invoke-Checked git @('clone',$Url,$Path)
    } else {
        $status = & git -C $Path status --porcelain
        if ($LASTEXITCODE -ne 0 -or $status) { throw "Dependency checkout is dirty or inaccessible: $Path" }
    }
    Invoke-Checked git @('-C',$Path,'fetch','--tags','origin',$Revision)
    Invoke-Checked git @('-C',$Path,'checkout','--detach',$Revision)
    Invoke-Checked git @('-C',$Path,'submodule','update','--init','--recursive')
    Invoke-Checked git @('-C',$Path,'rev-parse','HEAD')
}
function Find-CMake {
    $found = Get-Command cmake.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($found) { return $found.Source }
    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio/Installer/vswhere.exe'
    if (Test-Path $vswhere) {
        $paths = & $vswhere -products '*' -version '[17.0,18.0)' -requires Microsoft.VisualStudio.Component.VC.CMake.Project -find 'Common7/IDE/CommonExtensions/Microsoft/CMake/CMake/bin/cmake.exe'
        foreach ($path in $paths) { if (Test-Path $path -PathType Leaf) { return $path } }
    }
    $standalone = Join-Path $env:ProgramFiles 'CMake/bin/cmake.exe'
    if (Test-Path $standalone -PathType Leaf) { return $standalone }
    throw 'CMake not found. In Visual Studio Installer, add C++ CMake tools for Windows, or install standalone CMake 3.23 or later.'
}
try {
    $git = Get-Command git.exe -CommandType Application -ErrorAction Stop | Select-Object -First 1
    Write-Host "git.exe : $($git.Source)"
    $cmake = Find-CMake
    Write-Host "cmake.exe : $cmake"
    Invoke-Checked $cmake @('--version')
    if (-not (Test-Path (Join-Path $root 'CMakeLists.txt'))) { throw 'Incomplete source extraction' }
    Get-PinnedRepo 'https://github.com/alandtse/CommonLibSSE-NG.git' $common 'v10.1.0'
    Get-PinnedRepo 'https://github.com/microsoft/vcpkg.git' $vcpkg 'ee12231b20c95013c6638d845d04c91559a1d1ff'
    if (-not (Test-Path (Join-Path $vcpkg 'vcpkg.exe'))) {
        Invoke-Checked (Join-Path $vcpkg 'bootstrap-vcpkg.bat') @('-disableMetrics')
    }
    $env:VCPKG_MAX_CONCURRENCY = '2'
    $env:CMAKE_BUILD_PARALLEL_LEVEL = '2'
    # Limit MSBuild and vcpkg concurrency without multiplying compiler workers.
    $native = Join-Path $root 'build/native'
    $out = Join-Path $root 'out/Recorder'
    Invoke-Checked $cmake @('-S',$root,'-B',$native,'-G','Visual Studio 17 2022','-A','x64',
        "-DCMAKE_TOOLCHAIN_FILE=$vcpkg/scripts/buildsystems/vcpkg.cmake",
        '-DVCPKG_TARGET_TRIPLET=x64-windows-static-md',"-DSBO_COMMONLIB_SOURCE=$common")
    Invoke-Checked $cmake @('--build',$native,'--config','Release','--parallel','2')
    Invoke-Checked $cmake @('--install',$native,'--config','Release','--prefix',$out)
    if (-not (Test-Path (Join-Path $out 'SKSE/Plugins/SBORecorder.dll'))) { throw 'DLL missing after install' }
    if (-not (Test-Path (Join-Path $out 'SKSE/Plugins/SBORecorder/record.enable'))) { throw 'Opt-in marker missing after install' }
    Copy-Item (Join-Path $root 'LICENSE') (Join-Path $out 'LICENSE.txt') -Force
    New-Item -ItemType Directory -Force (Join-Path $out 'LICENSES') | Out-Null
    Copy-Item (Join-Path $root 'LICENSES/*') (Join-Path $out 'LICENSES') -Recurse -Force
    Compress-Archive -Path @((Join-Path $out 'SKSE'), (Join-Path $out 'LICENSE.txt'), (Join-Path $out 'LICENSES')) -DestinationPath (Join-Path $root 'out/SBORecorder-0.1.1.zip') -Force
    Write-Host 'Build complete. Recorder ZIP: out/SBORecorder-0.1.1.zip'
} catch {
    Write-Host "BUILD FAILED: $_"
    exit 1
} finally {
    Stop-Transcript
}
