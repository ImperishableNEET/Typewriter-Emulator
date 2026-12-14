[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$Godot,
    [string]$Executable
)

$ErrorActionPreference = 'Stop'
$root = Split-Path (Split-Path $PSScriptRoot)
$profiles = Join-Path $env:TEMP ('typewriter-legacy-' + [guid]::NewGuid())
$target = if ($Executable) {
    @('--main-pack', (Resolve-Path -LiteralPath $Executable).Path)
} else {
    @('--path', (Join-Path $root 'GodivaStudio'))
}
$script = Join-Path $PSScriptRoot 'published_session.gd'
$priorAppData = $env:APPDATA
$priorMachine = $env:TYPEWRITER_LEGACY_MACHINE
$priorMode = $env:TYPEWRITER_LEGACY_MODE
$fixtures = [ordered]@{ hilda = 'v0.2.1.hilda'; serena = 'v0.3.0.serena' }

try {
    foreach ($machine in $fixtures.Keys) {
        foreach ($mode in 'verify', 'recover', 'rewritten', 'interrupted') {
            $profile = if ($mode -eq 'rewritten') { "$machine-recover" } else { "$machine-$mode" }
            $env:APPDATA = Join-Path $profiles $profile
            $env:TYPEWRITER_LEGACY_MACHINE = $machine
            $env:TYPEWRITER_LEGACY_MODE = $mode
            $userDirectory = Join-Path $env:APPDATA 'Godiva Writing Room'
            New-Item -ItemType Directory -Force $userDirectory | Out-Null
            $primary = Join-Path $userDirectory "current.$machine"
            $fixture = Join-Path $PSScriptRoot $fixtures[$machine]
            if ($mode -eq 'rewritten') {
                Move-Item -LiteralPath "$primary.bak" -Destination "$primary.verified-backup"
            } elseif ($mode -eq 'recover') {
                Copy-Item -LiteralPath $fixture -Destination "$primary.bak"
                [IO.File]::WriteAllText($primary, '{}')
            } elseif ($mode -eq 'interrupted') {
                Copy-Item -LiteralPath $fixture -Destination "$primary.bak"
                [IO.File]::WriteAllText("$primary.tmp", '{"version":')
            } else {
                Copy-Item -LiteralPath $fixture -Destination $primary
            }
            Copy-Item -LiteralPath (Join-Path $PSScriptRoot "$machine-expected.json") -Destination (Join-Path $userDirectory 'expected.json')
            $marker = "LEGACY_$($machine.ToUpperInvariant())_$($mode.ToUpperInvariant())_OK"
            $log = Join-Path $env:APPDATA "$mode.log"
            & $Godot --headless @target --script $script --quit-after 600 *> $log
            if ($LASTEXITCODE -or !(Select-String -LiteralPath $log -SimpleMatch $marker) -or
                (Select-String -LiteralPath $log -Pattern '^ERROR:|SCRIPT ERROR:')) {
                Get-Content -LiteralPath $log -Tail 30
                throw "Legacy session check failed. See $log"
            }
            Write-Host "$marker ($log)"
        }
    }
} finally {
    $env:APPDATA = $priorAppData
    $env:TYPEWRITER_LEGACY_MACHINE = $priorMachine
    $env:TYPEWRITER_LEGACY_MODE = $priorMode
}
