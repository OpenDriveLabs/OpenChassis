# Runs the DriveBench virtual-driver suite in Roblox Studio through Umbilical.
# Usage: .\scripts\drivebench.ps1                      (all scenarios, hidden Studio)
#        .\scripts\drivebench.ps1 -Scenarios RestStability,SuspensionDrop
#        .\scripts\drivebench.ps1 -Open                (visible Studio)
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
	[switch]$Open,
	# Loads the telemetry dashboard plugin in the test place (plugin hook path enabled).
	[switch]$WithDashboard
)

$ErrorActionPreference = "Stop"
Set-Location (Split-Path -Parent $PSScriptRoot)

$json = @{ bench = "DriveBench"; scenarios = @($Scenarios) } | ConvertTo-Json -Compress

# Windows PowerShell 5.1 (and 7.x in Legacy mode) strips inner quotes when passing
# arguments to native executables, so escape them there.
$legacyArgs = ($PSVersionTable.PSVersion.Major -lt 7) -or ($PSNativeCommandArgumentPassing -eq "Legacy")
if ($legacyArgs) {
	$json = $json.Replace('"', '\"')
}

$studioMode = if ($Open) { "--open" } else { "--hidden" }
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
		umbilical test $project $studioMode --script apps/demo-place/tests/edit_check.luau --playtest $json --json
		$exitCode = $LASTEXITCODE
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
