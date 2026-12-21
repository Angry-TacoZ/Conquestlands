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
if (-not (Test-Path -LiteralPath $GodotConsole)) {
    Write-Error "Godot 4.8 console executable not found at: $GodotConsole"
}

$RepoRoot = Split-Path -Parent $PSScriptRoot
# Start-Process joins ArgumentList with spaces, so keep explicit quotes around the path.
$QuotedGamePath = '"{0}"' -f (Join-Path $RepoRoot "game")

$ScratchLogDir = $null
$hostProc = $null
$clientProc = $null
$hostDone = $false
$clientDone = $false
$hostCode = -1
$clientCode = -1
$hostLoaded = $false
$clientLoaded = $false

try {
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
    if (Test-Path -LiteralPath $HostOut) { Get-Content -LiteralPath $HostOut }
    if (Test-Path -LiteralPath $HostErr) { $err = Get-Content -LiteralPath $HostErr; if ($err) { Write-Output "--- HOST ERR ---"; $err } }

    Write-Output "=== CLIENT OUTPUT ==="
    if (Test-Path -LiteralPath $ClientOut) { Get-Content -LiteralPath $ClientOut }
    if (Test-Path -LiteralPath $ClientErr) { $err = Get-Content -LiteralPath $ClientErr; if ($err) { Write-Output "--- CLIENT ERR ---"; $err } }

    $hostCode = if ($hostDone) { $hostProc.ExitCode } else { -1 }
    $clientCode = if ($clientDone) { $clientProc.ExitCode } else { -1 }

    $hostLoaded = (Test-Path -LiteralPath $HostOut) -and [bool](Select-String -LiteralPath $HostOut -SimpleMatch '[AUTOTEST-HOST] PASS: world loaded' -Quiet)
    $clientLoaded = (Test-Path -LiteralPath $ClientOut) -and [bool](Select-String -LiteralPath $ClientOut -SimpleMatch '[AUTOTEST-CLIENT] PASS: world loaded' -Quiet)
}
finally {
    foreach ($p in @($hostProc, $clientProc)) {
        if ($null -ne $p -and -not $p.HasExited) {
            try { $p.Kill() } catch {}
        }
    }
    if ($null -ne $ScratchLogDir -and (Test-Path -LiteralPath $ScratchLogDir)) {
        Remove-Item -LiteralPath $ScratchLogDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}

Write-Output "Host ExitCode: $hostCode | Client ExitCode: $clientCode"
if ($hostCode -ne 0 -or $clientCode -ne 0) {
    exit 1
}
if (-not $hostLoaded -or -not $clientLoaded) {
    Write-Error "Missing world load confirmation (host=$hostLoaded, client=$clientLoaded)."
}
Write-Output "PASS: 2-process ENet multiplayer loopback verified!"
exit 0
