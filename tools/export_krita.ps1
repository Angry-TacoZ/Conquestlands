<#
.SYNOPSIS
Batch-exports Krita (.kra) working files from art/krita/ into game/assets/textures/.
#>
param(
    [string]$KritaExe = "C:\Program Files\Krita (x64)\bin\krita.exe"
)

$ErrorActionPreference = "Stop"
$RepoRoot = Split-Path -Parent $PSScriptRoot
$KritaDir = Join-Path $RepoRoot "art\krita"
$OutDir = Join-Path $RepoRoot "game\assets\textures"

if (-not (Test-Path $KritaExe)) {
    Write-Error "Krita executable not found at: $KritaExe"
}

if (-not (Test-Path $KritaDir)) {
    Write-Output "No art/krita directory found; nothing to export."
    exit 0
}

$KraFiles = Get-ChildItem -Path $KritaDir -Filter "*.kra" -File
if ($KraFiles.Count -eq 0) {
    Write-Output "No .kra files found in $KritaDir. Add .kra paint-overs there to export them."
    exit 0
}

New-Item -ItemType Directory -Path $OutDir -Force | Out-Null

foreach ($file in $KraFiles) {
    $dest = Join-Path $OutDir ($file.BaseName + ".png")
    Write-Output "Exporting $($file.Name) -> $dest"
    & $KritaExe --export --export-filename $dest $file.FullName
    if ($LASTEXITCODE -ne 0) {
        Write-Error "Krita export failed for $($file.FullName) with exit code $LASTEXITCODE"
    }
}

Write-Output "Exported $($KraFiles.Count) Krita texture(s) to $OutDir"
