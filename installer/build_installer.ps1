# One-click Windows Release Build & Single-EXE Installer Packaging Script
# Outputs the standalone GUI setup executable into installer/output/

param(
    [string]$QtBinDir = "F:\Qt\6.12.0\mingw_64\bin",
    [string]$MinGwBinDir = "F:\Qt\Tools\mingw1310_64\bin",
    [string]$CMakeBinDir = "F:\Qt\Tools\CMake_64\bin",
    [string]$Version = "1.3.0",
    [string]$ApkPath = "",
    [string]$FfmpegExePath = "",
    [switch]$SkipFfmpeg,
    [switch]$CleanBuild
)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"

$ProjectRoot = Split-Path -Parent $PSScriptRoot
$QtPrefixPath = Split-Path -Parent $QtBinDir
$BuildDir = Join-Path $ProjectRoot "build\windows_release"
$DistAppDir = Join-Path $PSScriptRoot "dist\Lanora"
$PayloadZip = Join-Path $PSScriptRoot "dist\Lanora-Payload.zip"
$OutputRoot = Join-Path $PSScriptRoot "output"
$SetupExePath = Join-Path $OutputRoot "Lanora-Setup-$Version.exe"
$IconPath = Join-Path $ProjectRoot "resources\icons\landrop.ico"
$SetupSrcDir = Join-Path $PSScriptRoot "setup_src"
$CscExe = "C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe"

$env:Path = "$MinGwBinDir;$QtBinDir;$CMakeBinDir;" + $env:Path

Write-Host "[1/5] Configuring & building Lanora (Release)..." -ForegroundColor Cyan
if ($CleanBuild -and (Test-Path $BuildDir)) {
    Write-Host "Cleaning previous Release build directory: $BuildDir" -ForegroundColor Yellow
    Remove-Item -Recurse -Force $BuildDir
}
cmake -S $ProjectRoot -B $BuildDir -G "MinGW Makefiles" `
    -DCMAKE_BUILD_TYPE=Release `
    "-DCMAKE_PREFIX_PATH=$QtPrefixPath" `
    "-DCMAKE_CXX_COMPILER=$MinGwBinDir\g++.exe" `
    "-DCMAKE_MAKE_PROGRAM=$MinGwBinDir\mingw32-make.exe" `
    -DLANDROP_BUILD_TESTS=OFF
if ($LASTEXITCODE -ne 0) { throw "CMake configure failed." }
cmake --build $BuildDir -j 8
if ($LASTEXITCODE -ne 0) { throw "CMake build failed." }

Write-Host "[2/5] Deploying Qt6 & QML runtime via windeployqt..." -ForegroundColor Cyan
if (Test-Path $DistAppDir) { Remove-Item -Recurse -Force $DistAppDir }
New-Item -ItemType Directory -Force -Path $DistAppDir | Out-Null
Copy-Item (Join-Path $BuildDir "Lanora.exe") $DistAppDir -Force

& "$QtBinDir\windeployqt.exe" `
    --release `
    --qmldir (Join-Path $ProjectRoot "qml") `
    --no-translations `
    --no-opengl-sw `
    (Join-Path $DistAppDir "Lanora.exe")
if ($LASTEXITCODE -ne 0) { throw "windeployqt failed." }

foreach ($dll in @("libgcc_s_seh-1.dll", "libstdc++-6.dll", "libwinpthread-1.dll")) {
    $dllPath = Join-Path $MinGwBinDir $dll
    if (Test-Path $dllPath) { Copy-Item $dllPath $DistAppDir -Force }
}

foreach ($req in @("Lanora.exe", "Qt6Core.dll", "Qt6Network.dll", "Qt6Multimedia.dll", "Qt6MultimediaQuick.dll")) {
    if (-not (Test-Path (Join-Path $DistAppDir $req))) {
        throw "Required runtime file missing from deployment: $req"
    }
}

if (-not $SkipFfmpeg) {
    $resolvedFfmpeg = $null
    if ($FfmpegExePath -and (Test-Path $FfmpegExePath)) {
        $resolvedFfmpeg = $FfmpegExePath
    } else {
        $cmd = Get-Command ffmpeg.exe -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($cmd) {
            $resolvedFfmpeg = $cmd.Source
        } else {
            $wingetRoot = Join-Path $env:LOCALAPPDATA "Microsoft\WinGet\Packages"
            if (Test-Path $wingetRoot) {
                $found = Get-ChildItem -Path $wingetRoot -Filter "ffmpeg.exe" -Recurse -ErrorAction SilentlyContinue |
                    Select-Object -First 1
                if ($found) { $resolvedFfmpeg = $found.FullName }
            }
        }
    }

    if ($resolvedFfmpeg -and (Test-Path $resolvedFfmpeg)) {
        Copy-Item $resolvedFfmpeg (Join-Path $DistAppDir "ffmpeg.exe") -Force
        $ffMb = [Math]::Round((Get-Item $resolvedFfmpeg).Length / 1MB, 1)
        Write-Host "Bundled ffmpeg.exe ($ffMb MB) from: $resolvedFfmpeg" -ForegroundColor Green
    } else {
        Write-Host "Warning: ffmpeg.exe not found; screen recording will fall back to QMediaRecorder and remote desktop will use JPEG mode." -ForegroundColor Yellow
    }
}

Write-Host "[3/5] Packing payload archive..." -ForegroundColor Cyan
if (Test-Path $PayloadZip) { Remove-Item -Force $PayloadZip }
Add-Type -AssemblyName System.IO.Compression.FileSystem
[System.IO.Compression.ZipFile]::CreateFromDirectory(
    $DistAppDir,
    $PayloadZip,
    [System.IO.Compression.CompressionLevel]::Optimal,
    $false
)

Write-Host "[4/5] Building standalone GUI installer EXE..." -ForegroundColor Cyan
if (Test-Path $OutputRoot) { Remove-Item -Recurse -Force $OutputRoot }
New-Item -ItemType Directory -Force -Path $OutputRoot | Out-Null

$iscc = Get-Command iscc -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source
if (-not $iscc -and (Test-Path "C:\Program Files (x86)\Inno Setup 6\ISCC.exe")) {
    $iscc = "C:\Program Files (x86)\Inno Setup 6\ISCC.exe"
}

if ($iscc) {
    & $iscc "/DMyAppVersion=$Version" (Join-Path $PSScriptRoot "LanDrop.iss")
    if ($LASTEXITCODE -ne 0) { throw "Inno Setup compilation failed." }
} elseif (Test-Path $CscExe) {
    $fxDir = Split-Path -Parent $CscExe
    $srcFiles = @(
        (Join-Path $SetupSrcDir "Program.cs"),
        (Join-Path $SetupSrcDir "InstallEngine.cs"),
        (Join-Path $SetupSrcDir "ModernInstallerControls.cs"),
        (Join-Path $SetupSrcDir "InstallerForm.cs")
    )
    & $CscExe `
        /nologo `
        /target:winexe `
        /optimize+ `
        /utf8output `
        "/win32icon:$IconPath" `
        "/out:$SetupExePath" `
        "/r:$fxDir\System.Windows.Forms.dll" `
        "/r:$fxDir\System.Drawing.dll" `
        "/r:$fxDir\System.IO.Compression.dll" `
        "/r:$fxDir\System.IO.Compression.FileSystem.dll" `
        "/resource:$PayloadZip,LanDrop.Payload.zip" `
        $srcFiles
    if ($LASTEXITCODE -ne 0) { throw "C# installer compilation failed." }
} else {
    throw "Neither Inno Setup 6 (ISCC.exe) nor .NET Framework csc.exe was found."
}

$sizeMb = [Math]::Round((Get-Item $SetupExePath).Length / 1MB, 2)
Write-Host "Windows installer ready: $SetupExePath ($sizeMb MB)" -ForegroundColor Green

Write-Host "[5/5] Collecting latest Android APK into installer/output/..." -ForegroundColor Cyan
$sourceApk = $null
if ($ApkPath -and (Test-Path $ApkPath)) {
    $sourceApk = Get-Item $ApkPath
} else {
    $buildRoot = Join-Path $ProjectRoot "build"
    if (Test-Path $buildRoot) {
        $apks = Get-ChildItem -Path $buildRoot -Filter "*.apk" -Recurse -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -notlike "*-unsigned.apk" } |
            Sort-Object LastWriteTime -Descending
        if (-not $apks) {
            $apks = Get-ChildItem -Path $buildRoot -Filter "*.apk" -Recurse -ErrorAction SilentlyContinue |
                Sort-Object LastWriteTime -Descending
        }
        $sourceApk = $apks | Select-Object -First 1
    }
}

if ($sourceApk) {
    $isDebugApk = $sourceApk.Name -match "debug"
    $apkOutName = if ($isDebugApk) { "Lanora-Android-$Version-debug.apk" } else { "Lanora-Android-$Version.apk" }
    $apkOutPath = Join-Path $OutputRoot $apkOutName
    Copy-Item $sourceApk.FullName $apkOutPath -Force
    $apkSizeMb = [Math]::Round((Get-Item $apkOutPath).Length / 1MB, 2)
    $apkTime = $sourceApk.LastWriteTime.ToString("yyyy-MM-dd HH:mm:ss")
    Write-Host "Android APK ready: $apkOutPath ($apkSizeMb MB, built $apkTime, from $($sourceApk.Name))" -ForegroundColor Green
    Write-Host "Note: If QML or core C++ changed, rebuild the Android APK in Qt Creator before distributing." -ForegroundColor DarkGray
} else {
    Write-Host "No Android APK found under build/ (skipping APK copy)." -ForegroundColor Yellow
}

Write-Host "All release artifacts collected in: $OutputRoot" -ForegroundColor Green
