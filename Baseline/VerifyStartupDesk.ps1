[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$Godot,
    [string]$Executable
)

$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$profileDir = Join-Path $env:TEMP ('godiva-player-tools\startup-' + [guid]::NewGuid())
$null = New-Item -ItemType Directory -Path $profileDir
$priorAppData = $env:APPDATA
$priorGuard = $env:TYPEWRITER_STARTUP_QA
$priorPhase = $env:TYPEWRITER_STARTUP_PHASE
$target = if ($Executable) {
    @('--main-pack', (Resolve-Path -LiteralPath $Executable).Path)
} else {
    @('--path', (Join-Path $root 'GodivaStudio'))
}
$test = Join-Path $PSScriptRoot 'startup_desk.gd'

function Invoke-StartedDeskCheck {
    param([string]$Marker, [string[]]$Arguments)

    $log = Join-Path $profileDir "$Marker.log"
    & $Godot --headless @target --quit-after 600 @Arguments *> $log
    if ($LASTEXITCODE -or !(Select-String -LiteralPath $log -SimpleMatch $Marker) -or
            (Select-String -LiteralPath $log -Pattern '^ERROR:|SCRIPT ERROR:')) {
        Get-Content -LiteralPath $log -Tail 30 | Write-Host
        throw "Startup check failed. See $log"
    }
    Write-Host $Marker
}

try {
    $env:APPDATA = $profileDir
    $env:TYPEWRITER_STARTUP_QA = 'isolated'
    foreach ($phase in 'seed', 'reopen', 'hilda') {
        $env:TYPEWRITER_STARTUP_PHASE = $phase
        Invoke-StartedDeskCheck "STARTUP_DESK_$($phase.ToUpperInvariant())_OK" @('--script', $test)
    }
    Invoke-StartedDeskCheck 'DRAFT_WRITTEN' @('--', '--draft-check-write')
    Invoke-StartedDeskCheck 'DRAFT_RESTORED' @('--', '--draft-check-read')
    Invoke-StartedDeskCheck 'STARTUP_DESK_HILDA_OK' @('--script', $test)
    $env:TYPEWRITER_STARTUP_PHASE = 'malformed'
    Invoke-StartedDeskCheck 'STARTUP_DESK_MALFORMED_OK' @('--script', $test)
} finally {
    $env:APPDATA = $priorAppData
    $env:TYPEWRITER_STARTUP_QA = $priorGuard
    $env:TYPEWRITER_STARTUP_PHASE = $priorPhase
}
