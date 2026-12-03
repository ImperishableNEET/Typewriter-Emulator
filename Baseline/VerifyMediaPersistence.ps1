[CmdletBinding()]
param(
    [string]$Executable = (Join-Path $PSScriptRoot '..\Typewriter Emulator.exe'),
    [string]$Godot = (Join-Path $env:TEMP 'godiva-player-tools\Godot_v4.4.1-stable_win64_console.exe')
)
$ErrorActionPreference = 'Stop'
$package = (Resolve-Path -LiteralPath $Executable).Path
$profileDir = Join-Path $env:TEMP ('typewriter-spools-' + [guid]::NewGuid())
$null = New-Item -ItemType Directory -Path $profileDir
$priorAppData = $env:APPDATA
$priorGuard = $env:MEDIA_PERSIST_QA
$priorPhase = $env:MEDIA_PERSIST_PHASE
try {
    $env:APPDATA = $profileDir
    $env:MEDIA_PERSIST_QA = 'isolated'
    foreach ($phase in 'seed','reopen') {
        $env:MEDIA_PERSIST_PHASE = $phase
        $log = Join-Path $profileDir "$phase.log"
        & $Godot --headless --main-pack $package --script (Join-Path $PSScriptRoot 'media_roundtrip.gd') --quit-after 900 *> $log
        $marker = 'MEDIA_SWITCH_' + $phase.ToUpperInvariant() + '_OK'
        if ($LASTEXITCODE -or !(Select-String -LiteralPath $log -SimpleMatch $marker) -or
                (Select-String -LiteralPath $log -Pattern '^ERROR:|SCRIPT ERROR:')) {
            Get-Content -LiteralPath $log -Tail 30 | Write-Host
            throw "Consumable persistence failed during $phase. See $log"
        }
        Write-Host $marker
    }
} finally {
    $env:APPDATA = $priorAppData
    $env:MEDIA_PERSIST_QA = $priorGuard
    $env:MEDIA_PERSIST_PHASE = $priorPhase
}
