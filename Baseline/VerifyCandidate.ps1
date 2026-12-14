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
$expectedHash = (Get-FileHash -LiteralPath $candidate -Algorithm SHA256).Hash
$runDirectory = Join-Path $env:TEMP ('typewriter-candidate-check-' + [guid]::NewGuid())
$null = New-Item -ItemType Directory -Path $runDirectory
$priorAppData = $env:APPDATA
$priorSerenaGuard = $env:SERENA_TEST_PROFILE

function Assert-CandidateHash {
    if ((Get-FileHash -LiteralPath $candidate -Algorithm SHA256).Hash -ne $expectedHash) {
        throw 'The packaged candidate changed during verification. Run the gate again on the final executable.'
    }
}

$suites = @(
    'Godiva/Verify.ps1'
    'Hilda/Verify.ps1'
    'TabStops/Verify.ps1'
    'VerifyStartupDesk.ps1'
    'VerifyMediaPersistence.ps1'
    'Legacy/Verify.ps1'
    'Legacy/VerifySaveDenial.ps1'
    'Legacy/VerifyForcedExit.ps1'
)
$serenaCases = [ordered]@{
    writing_desk = 'SERENA_WRITING_DESK_OK'
    selector = 'SERENA_SELECTOR_OK'
    detent_view = 'SERENA_DETENT_VIEW_OK'
    cycle_clutch = 'Cycle clutch baseline passed'
    service = 'SERENA_SERVICE_OK'
    tabulator = 'SERENA_TABULATOR_OK'
}

Write-Host "Candidate SHA-256 $expectedHash"
try {
    foreach ($suite in $suites) {
        Assert-CandidateHash
        $suitePath = Join-Path $PSScriptRoot $suite
        Write-Host "Running $suite"
        & $suitePath -Godot $engine -Executable $candidate
    }
    $env:SERENA_TEST_PROFILE = 'isolated'
    foreach ($case in $serenaCases.GetEnumerator()) {
        Assert-CandidateHash
        $env:APPDATA = Join-Path $runDirectory $case.Key
        $null = New-Item -ItemType Directory -Path $env:APPDATA
        $test = Join-Path $PSScriptRoot "Serena/$($case.Key).gd"
        $log = Join-Path $env:APPDATA 'result.log'
        & $engine --headless --main-pack $candidate --script $test --quit-after 1500 *> $log
        if ($LASTEXITCODE -or !(Select-String -LiteralPath $log -SimpleMatch $case.Value) -or
                (Select-String -LiteralPath $log -Pattern '^ERROR:|SCRIPT ERROR:')) {
            Get-Content -LiteralPath $log -Tail 30
            throw "Serena $($case.Key) failed. See $log"
        }
        Write-Host "$($case.Value) ($log)"
    }
    Assert-CandidateHash
    Write-Host "TYPEWRITER_CANDIDATE_OK $expectedHash"
} finally {
    $env:APPDATA = $priorAppData
    $env:SERENA_TEST_PROFILE = $priorSerenaGuard
}
