[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$Godot,
    [string]$Executable
)

$ErrorActionPreference = 'Stop'
$root = Split-Path (Split-Path $PSScriptRoot)
$profiles = Join-Path $env:TEMP ('typewriter-legacy-save-denial-' + [guid]::NewGuid())
$target = if ($Executable) {
    @('--main-pack', (Resolve-Path -LiteralPath $Executable).Path)
} else {
    @('--path', (Join-Path $root 'GodivaStudio'))
}
$test = Join-Path $PSScriptRoot 'published_session.gd'
$priorAppData = $env:APPDATA
$priorMachine = $env:TYPEWRITER_LEGACY_MACHINE
$priorMode = $env:TYPEWRITER_LEGACY_MODE
$fixtures = [ordered]@{ hilda = 'v0.2.1.hilda'; serena = 'v0.3.0.serena' }
$failures = [System.Collections.Generic.List[string]]::new()

function Invoke-DenialCheck([string]$Machine, [string]$Mode) {
    $env:TYPEWRITER_LEGACY_MACHINE = $Machine
    $env:TYPEWRITER_LEGACY_MODE = $Mode
    $marker = "LEGACY_$($Machine.ToUpperInvariant())_$($Mode.ToUpperInvariant())_OK"
    $log = Join-Path $env:APPDATA "$Mode.log"
    & $Godot --headless @target --script $test --quit-after 600 *> $log
    if ($LASTEXITCODE -or !(Select-String -LiteralPath $log -SimpleMatch $marker) -or
            (Select-String -LiteralPath $log -Pattern '^ERROR:|SCRIPT ERROR:')) {
        Get-Content -LiteralPath $log -Tail 30
        $failures.Add("Unexpected result from $Machine $Mode. See $log")
    }
}

try {
    foreach ($machine in $fixtures.Keys) {
        foreach ($blockedStep in 'stage', 'replace') {
            $env:APPDATA = Join-Path $profiles "$machine-$blockedStep"
            $directory = Join-Path $env:APPDATA 'Godiva Writing Room'
            New-Item -ItemType Directory -Force $directory | Out-Null
            $primary = Join-Path $directory "current.$machine"
            $backup = "$primary.bak"
            $pending = "$primary.tmp"
            $fixture = Join-Path $PSScriptRoot $fixtures[$machine]
            Copy-Item -LiteralPath $fixture -Destination $primary
            # Keep the backup distinct so the test detects a premature rotation.
            [IO.File]::WriteAllText($backup, [IO.File]::ReadAllText($fixture) + [Environment]::NewLine)
            Copy-Item -LiteralPath (Join-Path $PSScriptRoot "$machine-expected.json") -Destination (Join-Path $directory 'expected.json')
            $primaryHash = (Get-FileHash -LiteralPath $primary).Hash
            $backupHash = (Get-FileHash -LiteralPath $backup).Hash
            if ($blockedStep -eq 'stage') {
                [IO.File]::WriteAllText($pending, '')
            }
            $lockedPath = if ($blockedStep -eq 'stage') { $pending } else { $primary }
            $lock = [IO.File]::Open($lockedPath, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::Read)
            try {
                Invoke-DenialCheck $machine 'save_denied'
                if (!(Test-Path -LiteralPath $primary -PathType Leaf) -or
                        (Get-FileHash -LiteralPath $primary).Hash -ne $primaryHash) {
                    $failures.Add("$machine $blockedStep changed the primary after a denied save")
                }
                if (!(Test-Path -LiteralPath $backup -PathType Leaf) -or
                        (Get-FileHash -LiteralPath $backup).Hash -ne $backupHash) {
                    $failures.Add("$machine $blockedStep changed the backup after a denied save")
                }
            } finally {
                $lock.Dispose()
            }
            Invoke-DenialCheck $machine 'save_retry'
            Invoke-DenialCheck $machine 'save_retry_verify'
            if (!(Test-Path -LiteralPath $backup -PathType Leaf) -or
                    (Get-FileHash -LiteralPath $backup).Hash -ne $primaryHash) {
                $failures.Add("$machine $blockedStep did not rotate the preceding primary after retry")
            }
            Write-Host "Checked $machine under a denied $blockedStep and after retry. Logs $env:APPDATA"
        }
    }
    if ($failures.Count) {
        throw ($failures -join [Environment]::NewLine)
    }
    Write-Host 'SAVE_DENIAL_AND_RETRY_OK'
} finally {
    $env:APPDATA = $priorAppData
    $env:TYPEWRITER_LEGACY_MACHINE = $priorMachine
    $env:TYPEWRITER_LEGACY_MODE = $priorMode
}
