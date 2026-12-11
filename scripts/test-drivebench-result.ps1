$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/drivebench-result.ps1"

function New-ExampleReport {
    $scenarios = @(@{name='A';passed=$true}, @{name='B';passed=$true})
    $value = @{passed=$true; scenarios=$scenarios}
    return @{ok=$true;steps=@(@{name='DriveBench';kind='playtest';ok=$true;value=$value})}
}

function Assert-Rejected([string]$Raw) {
    try { Assert-DriveBenchResult -Json $Raw -Expected @('A','B') }
    catch { return }
    throw "Unexpectedly accepted $Raw"
}

Assert-DriveBenchResult -Json (New-ExampleReport | ConvertTo-Json -Depth 9) -Expected @('A','B')
Assert-Rejected '{'
Assert-Rejected 'null'
foreach ($mutate in @(
    { $r.ok=$false }
    { $r.ok='false' }
    { $r.steps=@() }
    { $r.steps+=$r.steps }
    { $r.steps[0].ok=$false }
    { $r.steps[0].kind='script' }
    { $r.steps[0].value.passed=$false }
    { $r.steps[0].value.scenarios=@() }
    { $r.steps[0].value.scenarios[1].name='A' }
    { $r.steps[0].value.scenarios[1].name='C' }
    { $r.steps[0].value.scenarios[0].passed='false' }
    { $r.steps[0].value.scenarios[1].passed=$false }
    { $r.steps[0].value.scenarios=@($r.steps[0].value.scenarios[0]) }
)) {
    $r = New-ExampleReport
    & $mutate
    Assert-Rejected ($r | ConvertTo-Json -Depth 9)
}
Write-Host 'DriveBench fixture passed. Rejected 15 invalid reports.'
