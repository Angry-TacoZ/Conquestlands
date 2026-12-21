<#
.SYNOPSIS
Real 2-process headless ENet multiplayer loopback verification for Conquestlands.
Spawns a Host process and a Client process over 127.0.0.1 and verifies handshake + world load.
#>
param(
    [string]$GodotConsole = (Join-Path $env:LOCALAPPDATA "Godot48\Godot_v4.8-stable_win64_console.exe"),
    [int]$Port = 7799
)

$ErrorActionPreference = "Stop"
$RepoRoot = Split-Path -Parent $PSScriptRoot
# Start-Process joins ArgumentList with spaces, so keep explicit quotes around the path.
$QuotedGamePath = '"{0}"' -f (Join-Path $RepoRoot "game")
$ScratchLogDir = Join-Path ([IO.Path]::GetTempPath()) ([IO.Path]::GetRandomFileName())
New-Item -ItemType Directory -Path $ScratchLogDir | Out-Null

$HostOut = Join-Path $ScratchLogDir "host_out.log"
$HostErr = Join-Path $ScratchLogDir "host_err.log"
$ClientOut = Join-Path $ScratchLogDir "client_out.log"
$ClientErr = Join-Path $ScratchLogDir "client_err.log"

$hostProc = Start-Process -WindowStyle Hidden -FilePath $GodotConsole `
    -ArgumentList @("--headless", "--path", $QuotedGamePath, "--", "--autohost", "$Port", "--autotest-mp") `
    -RedirectStandardOutput $HostOut -RedirectStandardError $HostErr -PassThru
$null = $hostProc.Handle

Start-Sleep -Milliseconds 700

$clientProc = Start-Process -WindowStyle Hidden -FilePath $GodotConsole `
    -ArgumentList @("--headless", "--path", $QuotedGamePath, "--", "--autojoin", "127.0.0.1", "$Port", "--autotest-mp") `
    -RedirectStandardOutput $ClientOut -RedirectStandardError $ClientErr -PassThru
$null = $clientProc.Handle

$timeoutMs = 25000
$hostDone = $hostProc.WaitForExit($timeoutMs)
$clientDone = $clientProc.WaitForExit($timeoutMs)

if ($hostDone) { $hostProc.WaitForExit() } else { $hostProc.Kill() }
if ($clientDone) { $clientProc.WaitForExit() } else { $clientProc.Kill() }

Write-Output "=== HOST OUTPUT ==="
if (Test-Path $HostOut) { Get-Content $HostOut }
if (Test-Path $HostErr) { $err = Get-Content $HostErr; if ($err) { Write-Output "--- HOST ERR ---"; $err } }

Write-Output "=== CLIENT OUTPUT ==="
if (Test-Path $ClientOut) { Get-Content $ClientOut }
if (Test-Path $ClientErr) { $err = Get-Content $ClientErr; if ($err) { Write-Output "--- CLIENT ERR ---"; $err } }

$hostCode = if ($hostDone) { $hostProc.ExitCode } else { -1 }
$clientCode = if ($clientDone) { $clientProc.ExitCode } else { -1 }

$hostLoaded = Select-String -LiteralPath $HostOut -SimpleMatch '[AUTOTEST-HOST] PASS: world loaded' -Quiet
$clientLoaded = Select-String -LiteralPath $ClientOut -SimpleMatch '[AUTOTEST-CLIENT] PASS: world loaded' -Quiet

Remove-Item -LiteralPath $ScratchLogDir -Recurse -Force -ErrorAction SilentlyContinue

Write-Output "Host ExitCode: $hostCode | Client ExitCode: $clientCode"
if ($hostCode -ne 0 -or $clientCode -ne 0) {
    exit 1
}
if (-not $hostLoaded -or -not $clientLoaded) {
    Write-Error "Missing world load confirmation (host=$hostLoaded, client=$clientLoaded)."
}
Write-Output "PASS: 2-process ENet multiplayer loopback verified!"
exit 0
