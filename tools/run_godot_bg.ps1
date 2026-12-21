[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$Executable = (Join-Path $env:LOCALAPPDATA "Godot48\Godot_v4.8-stable_win64_console.exe"),
    [string]$ProjectPath = "",
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$PassArgs
)

Add-Type -AssemblyName System.Windows.Forms
$vs = [System.Windows.Forms.SystemInformation]::VirtualScreen
$offX = $vs.Right + 200
$offY = $vs.Top

$exeName = Split-Path -Leaf $Executable
if ([string]::IsNullOrWhiteSpace($ProjectPath) -and ($exeName -match "Godot")) {
    $repoRoot = Split-Path -Parent $PSScriptRoot
    $ProjectPath = Join-Path $repoRoot "game"
}

$finalArgs = New-Object System.Collections.Generic.List[string]
$finalArgs.Add("--windowed")
$finalArgs.Add("--position")
$finalArgs.Add("$offX,$offY")
$finalArgs.Add("--audio-driver")
$finalArgs.Add("Dummy")

if (-not [string]::IsNullOrWhiteSpace($ProjectPath)) {
    $finalArgs.Add("--path")
    $finalArgs.Add($ProjectPath)
}

$hasSep = $false
if ($null -ne $PassArgs) {
    foreach ($a in $PassArgs) {
        if ($a -eq "--") { $hasSep = $true }
        $finalArgs.Add($a)
    }
}

if (-not $hasSep) {
    $finalArgs.Add("--")
}
$finalArgs.Add("--no-capture")

Write-Host "[BG] Launching $exeName off-screen at ($offX,$offY) with Dummy audio and --no-capture"
$ErrorActionPreference = "Continue"
& $Executable @finalArgs
$rc = $LASTEXITCODE
if (-not $?) { if ($rc -eq 0) { $rc = 1 } }
exit $rc
