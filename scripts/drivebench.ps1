# Runs the DriveBench virtual-driver suite in Roblox Studio through Umbilical.
# Usage: .\scripts\drivebench.ps1                      (all scenarios, hidden Studio)
#        .\scripts\drivebench.ps1 -Quick               (6 high-signal smoke scenarios, ~35s)
#        .\scripts\drivebench.ps1 -Scenarios RestStability,SuspensionDrop
#        .\scripts\drivebench.ps1 -Open                (visible Studio)
#        .\scripts\drivebench.ps1 -Show                (fresh Studio in a visible window)
#        .\scripts\drivebench.ps1 -WithDashboard       (telemetry dashboard plugin loaded)
param(
	[string[]]$Scenarios = @(
		# Static checks (apps/demo-place/src/server/DriveStaticChecks.luau)
		"BaselineTrackCheck", "BaselineCarHealth",
		"Phase1CleanCarCheck", "Phase2ShapecastCheck", "Phase3TirePowertrainCheck",
		"Phase4SimcadeCheck", "Phase5MultiplayerCheck", "Phase6SdkCheck", "ContactEdgeProbe",
		# Maneuvers (apps/demo-place/src/server/DriveBench.luau MANEUVER_RUNNERS)
		"RestStability", "StraightAcceleration", "StepSteerLeftRight", "BrakeAndReverse",
		"BrakeAndSteer", "SuspensionDrop", "SuspensionBumps", "SuspensionSlope",
		"SurfaceGripComparison", "SeatEntryStability", "WheelJitterCheck",
		"HighDropNoPenetration", "HighSpeedWallImpact", "ObstacleCurbCheck",
		"ObstacleCoastNoBoost", "FlatCoastControl", "ObstacleEdgeRest",
		"ObstacleStepCoastLowSpeed", "ObstacleTallStepCoast", "ObstacleWallCoast",
		# Budgets last, so it measures the whole run
		"ProfilerSanity"
	),
	[switch]$Quick,
	[switch]$Open,
	# Starts a fresh Studio like the default run, but in a visible window.
	[switch]$Show,
	# Loads the telemetry dashboard plugin in the test place (plugin hook path enabled).
	[switch]$WithDashboard
)

$ErrorActionPreference = "Stop"
Set-Location (Split-Path -Parent $PSScriptRoot)

if ($Quick -and -not $PSBoundParameters.ContainsKey('Scenarios')) {
	$Scenarios = @(
		"BaselineCarHealth",
		"RestStability",
		"StraightAcceleration",
		"StepSteerLeftRight",
		"SuspensionDrop",
		"ProfilerSanity"
	)
}

. "$PSScriptRoot/drivebench-result.ps1"
$fullSuite = !$Quick -and !$PSBoundParameters.ContainsKey('Scenarios') -and !$WithDashboard
$json = @{ bench = "DriveBench"; scenarios = @($Scenarios) } | ConvertTo-Json -Compress

# Windows PowerShell 5.1 (and 7.x in Legacy mode) strips inner quotes when passing
# arguments to native executables, so escape them there.
$legacyArgs = ($PSVersionTable.PSVersion.Major -lt 7) -or ($PSNativeCommandArgumentPassing -eq "Legacy")
if ($legacyArgs) {
	$json = $json.Replace('"', '\"')
}

$studioMode = if ($Open) { @("--open") } elseif ($Show) { @("--hidden", "--show") } else { @("--hidden") }
$project = if ($WithDashboard) { "apps/demo-place/with-dashboard.project.json" } else { "apps/demo-place/default.project.json" }

# One DriveBench at a time on this machine: parallel Studio instances slow each other
# down enough to fail timing-sensitive scenarios. Messages go to stderr so that
# stdout stays pure JSON.
$lockTimeout = [TimeSpan]::FromMinutes(30)
$mutex = New-Object System.Threading.Mutex($false, "Global\OpenChassisDriveBench")
$locked = $false
$exitCode = 1
try {
	try {
		$locked = $mutex.WaitOne(0)
		if (-not $locked) {
			[Console]::Error.WriteLine("Waiting for another DriveBench run to finish...")
			$locked = $mutex.WaitOne($lockTimeout)
		}
	} catch [System.Threading.AbandonedMutexException] {
		# The previous owner died without releasing; the mutex is ours now.
		$locked = $true
	}

	if ($locked) {
		$before = Get-DriveBenchSource
		$version = umbilical --version
		if ($LASTEXITCODE -ne 0) { throw 'Cannot read Umbilical version' }
		$report = umbilical test $project $studioMode --script apps/demo-place/tests/edit_check.luau --playtest $json --json
		$exitCode = $LASTEXITCODE
		$raw = ($report -join [Environment]::NewLine).Trim()
		if ($exitCode -eq 0 -and !$raw.StartsWith('{')) { throw 'Expected a JSON object from Umbilical' }
		if ($exitCode -ne 0) {
			Write-Output $raw
		} else {
			try {
				Assert-DriveBenchResult -Json $raw -Expected $Scenarios
			} catch {
				Write-Output $raw
				throw
			}
			$after = Get-DriveBenchSource
			if ($before.head -ne $after.head) { throw 'Revision changed during DriveBench' }
			$hash = [Security.Cryptography.SHA256]::Create()
			try {
				$digest = [BitConverter]::ToString($hash.ComputeHash([Text.Encoding]::UTF8.GetBytes($raw))).Replace('-', '')
			} finally { $hash.Dispose() }
			$evidence = @{
				head = $before.head
				umbilical = $version
				clean = $before.clean -and $after.clean
				fullSuite = $fullSuite
				eligible = $fullSuite -and $before.clean -and $after.clean
				scenarios = @($Scenarios)
				verifiedAt = [DateTimeOffset]::UtcNow.ToString('o')
				reportSha256 = $digest
			}
			# Keep the original report byte representation available for digest verification.
			$receipt = $evidence | ConvertTo-Json -Compress
			Write-Output ('{"evidence":' + $receipt + ',' + $raw.Substring(1))
		}
	} else {
		[Console]::Error.WriteLine("DriveBench lock not acquired within $($lockTimeout.TotalMinutes) minutes; another run is still active.")
	}
} finally {
	if ($locked) {
		$mutex.ReleaseMutex()
	}
	$mutex.Dispose()
}
exit $exitCode
