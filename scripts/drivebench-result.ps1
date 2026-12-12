# Validate the exact set requested, even when the native command returned zero.
function Assert-DriveBenchResult {
    param(
        [Parameter(Mandatory)][string]$Json,
        [Parameter(Mandatory)][string[]]$Expected
    )
    $ErrorActionPreference = 'Stop'
    $report = ConvertFrom-Json -InputObject $Json
    if ($report -is [array] -or $report.ok -isnot [bool] -or !$report.ok -or $report.steps -isnot [array]) {
        throw 'DriveBench did not return a successful report'
    }
    $bench = @($report.steps | Where-Object { $_.name -ceq 'DriveBench' -and $_.kind -ceq 'playtest' })
    if ($bench.Count -ne 1) { throw 'Expected exactly one DriveBench playtest' }
    foreach ($step in $report.steps) {
        if ($step.ok -isnot [bool] -or !$step.ok) { throw "Failed step $($step.name)" }
    }
    $value = $bench[0].value
    if ($value.passed -isnot [bool] -or !$value.passed -or $value.scenarios -isnot [array]) {
        throw 'DriveBench did not pass'
    }
    $pending = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($name in $Expected) {
        if ([string]::IsNullOrWhiteSpace($name) -or !$pending.Add($name)) { throw 'Invalid requested scenario list' }
    }
    if (!$pending.Count) { throw 'No scenarios requested' }
    foreach ($scenario in $value.scenarios) {
        if ($scenario.name -isnot [string] -or !$pending.Remove($scenario.name)) {
            throw "Duplicate or unexpected scenario $($scenario.name)"
        }
        if ($scenario.passed -isnot [bool] -or !$scenario.passed) {
            throw "Scenario failed $($scenario.name)"
        }
    }
    if ($pending.Count) { throw "Missing scenarios $($pending -join ', ')" }
}

function Get-DriveBenchSource {
    $head = git rev-parse --verify HEAD
    if ($LASTEXITCODE -ne 0) { throw 'Cannot resolve benchmark revision' }
    $changes = git status --porcelain --untracked-files=normal
    if ($LASTEXITCODE -ne 0) { throw 'Cannot verify benchmark working tree' }
    return @{ head = $head; clean = !$changes }
}
