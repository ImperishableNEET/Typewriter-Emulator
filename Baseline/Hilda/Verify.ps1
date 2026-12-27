[CmdletBinding()]
param(
    [string]$Executable = (Join-Path $PSScriptRoot '..\..\Typewriter Emulator.exe'),
    [string]$Godot = (Join-Path $env:TEMP 'godiva-player-tools\Godot_v4.4.1-stable_win64_console.exe')
)
$ErrorActionPreference = 'Stop'
$candidate = (Resolve-Path -LiteralPath $Executable).Path
$engine = (Resolve-Path -LiteralPath $Godot).Path
$folder = New-Item -ItemType Directory -Path (Join-Path $env:TEMP ('hilda-check-' + [guid]::NewGuid()))
$originalAppData = $env:APPDATA
$originalGuard = $env:HILDA_QA
try {
    $env:APPDATA = $folder.FullName
    $env:HILDA_QA = 'isolated'
    $log = Join-Path $folder.FullName 'result.log'
    & $engine --headless --main-pack $candidate --quit-after 1200 --script (Join-Path $PSScriptRoot 'first_action.gd') *> $log
    if ($LASTEXITCODE -or !(Select-String -LiteralPath $log -SimpleMatch 'HILDA_FIRST_ACTION_OK') -or (Select-String -LiteralPath $log -Pattern 'ERROR:')) {
        throw "Hilda action check failed. See $log"
    }
    Write-Host "HILDA_FIRST_ACTION_OK ($log)"
    $log = Join-Path $folder.FullName 'keyboard.log'
    & $engine --headless --main-pack $candidate --quit-after 1200 --script (Join-Path $PSScriptRoot 'keyboard.gd') *> $log
    if ($LASTEXITCODE -or !(Select-String -LiteralPath $log -SimpleMatch 'HILDA_KEYBOARD_OK') -or (Select-String -LiteralPath $log -Pattern 'ERROR:')) {
        throw "Hilda keyboard check failed. See $log"
    }
    Write-Host "HILDA_KEYBOARD_OK ($log)"
    $log = Join-Path $folder.FullName 'carriage.log'
    & $engine --headless --main-pack $candidate --quit-after 1200 --script (Join-Path $PSScriptRoot 'carriage.gd') *> $log
    if ($LASTEXITCODE -or !(Select-String -LiteralPath $log -SimpleMatch 'HILDA_CARRIAGE_OK') -or (Select-String -LiteralPath $log -Pattern 'ERROR:')) {
        Get-Content -LiteralPath $log -Tail 30 | Write-Host
        throw "Hilda carriage check failed. See $log"
    }
    Write-Host "HILDA_CARRIAGE_OK ($log)"
    foreach ($check in @{paper_handling='HILDA_PAPER_HANDLING_OK';hand_return='HILDA_HAND_RETURN_OK';operator='HILDA_PARITY_OK'; documents='HILDA_DOCUMENTS_OK'; pointer='HILDA_POINTER_OK'; escapement='HILDA_ESCAPEMENT_OK'; inspection='HILDA_INSPECTION_OK'; correcting_space='HILDA_CORRECTING_SPACE_OK'; backspace='HILDA_BACKSPACE_OK'; ribbon='HILDA_RIBBON_OK'; postcard_flex='HILDA_POSTCARD_FLEX_OK'; paper_edges='HILDA_PAPER_EDGES_OK'}.GetEnumerator()) {
        $env:APPDATA = (New-Item -ItemType Directory -Path (Join-Path $folder.FullName $check.Key)).FullName
        $log = Join-Path $folder.FullName "$($check.Key).log"
        & $engine --headless --main-pack $candidate --quit-after 1200 --script (Join-Path $PSScriptRoot "$($check.Key).gd") *> $log
        if ($LASTEXITCODE -or !(Select-String -LiteralPath $log -SimpleMatch $check.Value) -or (Select-String -LiteralPath $log -Pattern 'ERROR:')) {
            Get-Content -LiteralPath $log -Tail 30 | Write-Host
            throw "Hilda $($check.Key) check failed. See $log"
        }
        Write-Host "$($check.Value) ($log)"
    }
} finally {
    $env:APPDATA = $originalAppData
    $env:HILDA_QA = $originalGuard
}
