<#
.SYNOPSIS
Exports Conquestlands to a self-contained Windows x86_64 executable (build/windows/Conquestlands.exe).
#>
param(
    [string]$GodotConsole = (Join-Path $env:LOCALAPPDATA "Godot48\Godot_v4.8-stable_win64_console.exe")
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
