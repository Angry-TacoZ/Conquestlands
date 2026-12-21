<#
.SYNOPSIS
Launches two side-by-side Godot 4.8 Conquestlands windows for local 1v1 multiplayer testing,
and prints this PC's LAN IPv4 addresses for 2-PC testing.
#>
param(
    [string]$GodotExe = (Join-Path $env:LOCALAPPDATA "Godot48\Godot_v4.8-stable_win64.exe")
)

$ErrorActionPreference = "Stop"
$RepoRoot = Split-Path -Parent $PSScriptRoot
# Start-Process joins ArgumentList with spaces, so keep explicit quotes around the path.
$QuotedGamePath = '"{0}"' -f (Join-Path $RepoRoot "game")

if (-not (Test-Path $GodotExe)) {
    Write-Error "Godot 4.8 GUI executable not found at: $GodotExe"
}

Write-Output "=== Conquestlands Local / LAN IP Info ==="
Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
    Where-Object { $_.IPAddress -notmatch '^127\.|^169\.254\.' } |
    Select-Object InterfaceAlias, IPAddress |
    Format-Table -AutoSize

Write-Output "Launching 2 Conquestlands windows side-by-side..."
Start-Process -FilePath $GodotExe -ArgumentList @("--path", $QuotedGamePath, "--position", "20,40", "--resolution", "920x560")
Start-Sleep -Milliseconds 400
Start-Process -FilePath $GodotExe -ArgumentList @("--path", $QuotedGamePath, "--position", "960,40", "--resolution", "920x560")
