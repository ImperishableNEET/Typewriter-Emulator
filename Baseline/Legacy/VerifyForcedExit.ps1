[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$Godot,
    [Parameter(Mandatory)]
    [string]$Executable
)

$ErrorActionPreference = 'Stop'
$engine = (Resolve-Path -LiteralPath $Godot).Path
$candidate = (Resolve-Path -LiteralPath $Executable).Path
$test = Join-Path $PSScriptRoot 'published_session.gd'
$profiles = Join-Path $env:TEMP ('typewriter-legacy-forced-exit-' + [guid]::NewGuid())
$fixtures = [ordered]@{ hilda = 'v0.2.1.hilda'; serena = 'v0.3.0.serena' }
$settings = 'APPDATA', 'TYPEWRITER_LEGACY_MACHINE', 'TYPEWRITER_LEGACY_MODE', 'TYPEWRITER_SAVE_BOUNDARY'
$prior = @{}
foreach ($name in $settings) { $prior[$name] = [Environment]::GetEnvironmentVariable($name) }

function Stop-AtBoundary([string]$Marker, [string]$Boundary) {
    $start = [Diagnostics.ProcessStartInfo]::new($engine)
    foreach ($argument in @('--headless', '--main-pack', $candidate, '--script', $test)) {
        $start.ArgumentList.Add($argument)
    }
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $child = [Diagnostics.Process]::Start($start)
    try {
        $timer = [Diagnostics.Stopwatch]::StartNew()
        while (!(Test-Path -LiteralPath $Marker)) {
            if ($child.HasExited) { throw "Save process exited before $Boundary" }
            if ($timer.Elapsed.TotalSeconds -ge 30) { throw "Save process did not reach $Boundary" }
            Start-Sleep -Milliseconds 30
        }
        # A marker can appear before Godot has flushed and closed it.
        $pattern = '^' + [regex]::Escape($Boundary) + ':(\d+)$'
        do {
            $match = [regex]::Match([IO.File]::ReadAllText($Marker), $pattern)
            if ($match.Success) { break }
            if ($child.HasExited -or $timer.Elapsed.TotalSeconds -ge 30) {
                throw "Save process did not finish writing the $Boundary marker"
            }
            Start-Sleep -Milliseconds 30
        } while ($true)
        $writer = Get-Process -Id ([int]$match.Groups[1].Value)
        $child.Kill($true)
        if (!$child.WaitForExit(10000)) { throw "Save process did not stop at $Boundary" }
        if (!$writer.WaitForExit(10000)) { throw "Godot writer was still running after $Boundary" }
        $writer.Dispose()
        if (!$child.ExitCode) { throw "Save process exited normally at $Boundary" }
    } finally {
        if (!$child.HasExited) {
            $child.Kill($true)
            $null = $child.WaitForExit(10000)
        }
        $child.Dispose()
    }
}

try {
    foreach ($machine in $fixtures.Keys) {
        foreach ($boundary in 'pending_opened', 'before_publish', 'after_publish') {
            $env:APPDATA = Join-Path $profiles "$machine-$boundary"
            $env:TYPEWRITER_LEGACY_MACHINE = $machine
            $env:TYPEWRITER_LEGACY_MODE = 'crash_save'
            $env:TYPEWRITER_SAVE_BOUNDARY = $boundary
            $directory = Join-Path $env:APPDATA 'Godiva Writing Room'
            $null = New-Item -ItemType Directory -Force $directory
            $primary = Join-Path $directory "current.$machine"
            $backup = "$primary.bak"
            $fixture = Join-Path $PSScriptRoot $fixtures[$machine]
            Copy-Item -LiteralPath $fixture -Destination $primary
            [IO.File]::WriteAllText($backup, [IO.File]::ReadAllText($fixture) + [Environment]::NewLine)
            Copy-Item -LiteralPath (Join-Path $PSScriptRoot "$machine-expected.json") -Destination (Join-Path $directory 'expected.json')
            $primaryHash = (Get-FileHash -LiteralPath $primary).Hash
            $backupHash = (Get-FileHash -LiteralPath $backup).Hash

            Stop-AtBoundary (Join-Path $directory 'save-boundary') $boundary
            $published = $boundary -eq 'after_publish'
            if (((Get-FileHash -LiteralPath $primary).Hash -ne $primaryHash) -ne $published) {
                throw "$machine $boundary left the wrong primary"
            }
            if ((Get-FileHash -LiteralPath $backup).Hash -ne $backupHash) {
                throw "$machine $boundary changed the previous backup"
            }
            if ((Test-Path -LiteralPath "$primary.tmp") -eq $published) {
                throw "$machine $boundary left the wrong staged primary state"
            }
            if ($boundary -eq 'pending_opened') {
                if ((Get-Item -LiteralPath "$primary.tmp").Length -ne 0 -or
                        (Test-Path -LiteralPath "$backup.tmp")) {
                    throw "$machine had already written data at the pending-opened checkpoint"
                }
            } elseif ((Get-FileHash -LiteralPath "$backup.tmp").Hash -ne $primaryHash) {
                throw "$machine did not stage the previous primary before replacement"
            }
            $env:TYPEWRITER_LEGACY_MODE = if ($published) { 'save_retry_verify' } else { 'verify' }
            $marker = "LEGACY_$($machine.ToUpperInvariant())_$($env:TYPEWRITER_LEGACY_MODE.ToUpperInvariant())_OK"
            $log = Join-Path $env:APPDATA 'reopen.log'
            & $engine --headless --main-pack $candidate --script $test --quit-after 600 *> $log
            if ($LASTEXITCODE -or !(Select-String -LiteralPath $log -SimpleMatch $marker) -or
                    (Select-String -LiteralPath $log -Pattern '^ERROR:|SCRIPT ERROR:')) {
                Get-Content -LiteralPath $log -Tail 30
                throw "$machine failed to reopen after forced exit at $boundary. See $log"
            }
            Write-Host "Forced exit verified for $machine at $boundary ($log)"
        }
    }
    Write-Host 'FORCED_EXIT_RECOVERY_OK'
} finally {
    foreach ($name in $settings) { [Environment]::SetEnvironmentVariable($name, $prior[$name]) }
}
