param(
    [string]$Os = "win",
    [string]$Arch = "x64",
    [string]$QtVersion = ""
)

$ErrorActionPreference = "Stop"
$env:QT_QPA_PLATFORM = "offscreen"

$workDir = (Get-Location).Path
$qt1Dir = Join-Path $workDir "qt1"
$qt2Dir = Join-Path $workDir "qt2"
$jinstallPs1 = Join-Path $PSScriptRoot "jinstall.ps1"

function Clear-J98RegistryEntries {
    $exactKeys = @(
        "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\J 9.8",
        "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\J9.8",
        "HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\J 9.8",
        "HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\J9.8",
        "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\J 9.8",
        "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\J9.8",
        "HKCU:\Software\Jsoftware",
        "HKLM:\Software\Jsoftware",
        "HKLM:\SOFTWARE\WOW6432Node\Jsoftware"
    )

    foreach ($key in $exactKeys) {
        if (Test-Path -LiteralPath $key) {
            Remove-Item -LiteralPath $key -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    $uninstallRoots = @(
        "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*",
        "HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*",
        "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*"
    )

    foreach ($root in $uninstallRoots) {
        Get-ItemProperty -Path $root -ErrorAction SilentlyContinue |
            Where-Object {
                $_.PSObject.Properties.Match("DisplayName").Count -gt 0 -and
                ($_.DisplayName -like "J 9.8*" -or $_.DisplayName -like "J9.8*")
            } |
            ForEach-Object {
                Remove-Item -LiteralPath $_.PSPath -Recurse -Force -ErrorAction SilentlyContinue
            }
    }
}

function Get-ArtifactNames {
    param([string]$OsName, [string]$ArchName)
    switch ("$($OsName.ToLowerInvariant()):$($ArchName.ToLowerInvariant())") {
        "win:x64"       { return @{ Slim = "jqt-win-slim.zip";     Full = "jqt-win.zip" } }
        "windows:x64"   { return @{ Slim = "jqt-win-slim.zip";     Full = "jqt-win.zip" } }
        "win:x86"       { return @{ Slim = "jqt-win32-slim.zip";   Full = "jqt-win32.zip" } }
        "windows:x86"   { return @{ Slim = "jqt-win32-slim.zip";   Full = "jqt-win32.zip" } }
        "win:arm64"     { return @{ Slim = "jqt-winarm64-slim.zip"; Full = "jqt-winarm64.zip" } }
        "windows:arm64" { return @{ Slim = "jqt-winarm64-slim.zip"; Full = "jqt-winarm64.zip" } }
        default { throw "Unsupported Windows OS/Arch: $OsName/$ArchName" }
    }
}

function Get-ReleaseZipInfo {
    param([string]$OsName, [string]$ArchName)
    switch ("$($OsName.ToLowerInvariant()):$($ArchName.ToLowerInvariant())") {
        "win:x86"       { return @{ Zip = "w32.zip";    Folder = "j32" } }
        "windows:x86"   { return @{ Zip = "w32.zip";    Folder = "j32" } }
        "win:x64"       { return @{ Zip = "w64.zip";    Folder = "j64" } }
        "windows:x64"   { return @{ Zip = "w64.zip";    Folder = "j64" } }
        "win:arm64"     { return @{ Zip = "warm64.zip"; Folder = "j64" } }
        "windows:arm64" { return @{ Zip = "warm64.zip"; Folder = "j64" } }
        default { throw "Unsupported Windows release jconsole zip: $OsName/$ArchName" }
    }
}

function Find-LocalArtifact {
    param([string]$Name)
    $match = Get-ChildItem -Path $workDir -Filter $Name -File -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($match) { return $match.FullName }
    return $null
}

function Resolve-BinDir {
    param([string]$RootDir)
    $j98Bin = Join-Path $RootDir "j9.8\bin"
    if (Test-Path $j98Bin) { return $j98Bin }
    $bin = Join-Path $RootDir "bin"
    if (Test-Path $bin) { return $bin }
    New-Item -ItemType Directory -Path $j98Bin -Force | Out-Null
    return $j98Bin
}

function Expand-FlattenedZip {
    param(
        [string]$ZipPath,
        [string]$DestDir,
        [string]$ExpectedFolder = ""
    )
    $tmpDir = Join-Path ([System.IO.Path]::GetTempPath()) ("joverlay_" + [System.Guid]::NewGuid().ToString("N"))
    New-Item -ItemType Directory -Path $tmpDir -Force | Out-Null
    try {
        Expand-Archive -Path $ZipPath -DestinationPath $tmpDir -Force
        $sourceRoot = $tmpDir
        if ($ExpectedFolder) {
            $expectedPath = Join-Path $tmpDir $ExpectedFolder
            if (Test-Path $expectedPath) {
                $sourceRoot = $expectedPath
            }
        } else {
            $topDirs = Get-ChildItem -Path $tmpDir -Directory | Where-Object { $_.Name -ne "__MACOSX" }
            if ($topDirs.Count -eq 1) {
                $sourceRoot = $topDirs[0].FullName
            }
        }
        Get-ChildItem -Path $sourceRoot -File -Recurse | ForEach-Object {
            Copy-Item -Path $_.FullName -Destination (Join-Path $DestDir $_.Name) -Force
        }
    } finally {
        Remove-Item -Path $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}

function Install-LocalArtifactOverlay {
    param([string]$RootDir, [string]$PkgName)
    $pkgPath = Find-LocalArtifact -Name $PkgName
    if (-not $pkgPath) {
        throw "Missing exact artifact '$PkgName' under $workDir."
    }
    $binDir = Resolve-BinDir -RootDir $RootDir
    Write-Host "Overlaying $pkgPath into $binDir ..."
    Expand-FlattenedZip -ZipPath $pkgPath -DestDir $binDir
}

function Install-ReleaseJconsoleOverlay {
    param([string]$RootDir, [string]$OsName, [string]$ArchName)
    $info = Get-ReleaseZipInfo -OsName $OsName -ArchName $ArchName
    $url = "https://github.com/jsoftware/jsource/releases/download/build/$($info.Zip)"
    $binDir = Resolve-BinDir -RootDir $RootDir
    $tmpZip = Join-Path ([System.IO.Path]::GetTempPath()) $info.Zip
    Write-Host "Downloading release jconsole overlay $url ..."
    Invoke-WebRequest -Uri $url -OutFile $tmpZip -UseBasicParsing
    try {
        Expand-FlattenedZip -ZipPath $tmpZip -DestDir $binDir -ExpectedFolder $info.Folder
    } finally {
        Remove-Item -Path $tmpZip -Force -ErrorAction SilentlyContinue
    }
}

function Test-InstalledJqt {
    param([string]$RootDir)
    Install-ReleaseJconsoleOverlay -RootDir $RootDir -OsName $Os -ArchName $Arch

    $jcon = Get-ChildItem -Path $RootDir -Filter "jconsole.exe" -File -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $jcon) { throw "Missing jconsole.exe under $RootDir" }
    & $jcon.FullName -js "exit 0[stderr JVERSION"
    if ($LASTEXITCODE -ne 0) { throw "jconsole.exe failed with exit code $LASTEXITCODE" }

    $jqt = Get-ChildItem -Path $RootDir -Filter "jqt.exe" -File -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $jqt) { throw "Missing jqt.exe under $RootDir" }
    & $jqt.FullName -js "exit 0[stderr JVERSION"
    if ($LASTEXITCODE -ne 0) { throw "jqt.exe failed with exit code $LASTEXITCODE" }
}

$pkgs = Get-ArtifactNames -OsName $Os -ArchName $Arch
$fullPath = Find-LocalArtifact -Name $pkgs.Full
$hasFull = [bool]$fullPath

if (Test-Path $qt1Dir) { Remove-Item -Path $qt1Dir -Recurse -Force }
if ($hasFull -and (Test-Path $qt2Dir)) { Remove-Item -Path $qt2Dir -Recurse -Force }

if (Test-Path $jinstallPs1) {
    Clear-J98RegistryEntries
    & $jinstallPs1 -Path $qt1Dir -Qt slim -NoAddons -NoShortcuts
}
Install-LocalArtifactOverlay -RootDir $qt1Dir -PkgName $pkgs.Slim

if ($hasFull) {
    if (Test-Path $jinstallPs1) {
        Clear-J98RegistryEntries
        & $jinstallPs1 -Path $qt2Dir -Qt full -NoAddons -NoShortcuts
    }
    Install-LocalArtifactOverlay -RootDir $qt2Dir -PkgName $pkgs.Full
}

Test-InstalledJqt -RootDir $qt1Dir
if ($hasFull) {
    Test-InstalledJqt -RootDir $qt2Dir
}

Write-Host "Windows jinstall test passed ($Os/$Arch, Qt=$QtVersion, FullArtifact=$hasFull)."

