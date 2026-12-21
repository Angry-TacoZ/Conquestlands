<#
.SYNOPSIS
Exports Conquestlands to a self-contained Windows x86_64 executable (build/windows/Conquestlands.exe).
#>
param(
    [string]$GodotConsole = (Join-Path $env:LOCALAPPDATA "Godot48\Godot_v4.8-stable_win64_console.exe"),
    [switch]$SkipPackage,
    [int]$MaxBuilds = 5
)

$ErrorActionPreference = "Stop"
$RepoRoot = Split-Path -Parent $PSScriptRoot
$GamePath = Join-Path $RepoRoot "game"
$OutDir = Join-Path $RepoRoot "build\windows"
$OutExe = Join-Path $OutDir "Conquestlands.exe"

if (-not (Test-Path $GodotConsole)) {
    Write-Error "Godot 4.8 console executable not found at: $GodotConsole"
}

New-Item -ItemType Directory -Path $OutDir -Force | Out-Null

Write-Output "Exporting Conquestlands to $OutExe ..."
& $GodotConsole --headless --path $GamePath --export-release "Windows Desktop" $OutExe
if ($LASTEXITCODE -ne 0) {
    Write-Error "Godot export failed with exit code $LASTEXITCODE"
}

if (-not (Test-Path $OutExe)) {
    Write-Error "Expected output executable was not created at $OutExe"
}

Write-Output "Export succeeded!"
Get-ChildItem $OutDir -File | Select-Object Name, Length | Format-Table -AutoSize

if (-not $SkipPackage) {
    $ShareDir = Join-Path $RepoRoot "build\share"
    $LocalBuildsDir = Join-Path $RepoRoot "build\local_builds"
    $Packager = Join-Path $PSScriptRoot "serve_builds.py"
    Write-Output "Packaging build into $ShareDir\conquestlands_builds and $LocalBuildsDir (keeping $MaxBuilds most recent)..."
    & python $Packager --package --windows-dir $OutDir --share-dir $ShareDir --local-dir $LocalBuildsDir --max-builds $MaxBuilds
    if ($LASTEXITCODE -ne 0) {
        Write-Error "Build packaging failed with exit code $LASTEXITCODE"
    }
    Write-Output "Local archived builds: $LocalBuildsDir"
    Write-Output "List/launch versions:  python tools/serve_builds.py --list"
    Write-Output "Share on LAN:          python tools/serve_builds.py"
}
