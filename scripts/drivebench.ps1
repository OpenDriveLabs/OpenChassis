# Runs the DriveBench virtual-driver suite in Roblox Studio through Umbilical.
# Usage: .\scripts\drivebench.ps1                      (all scenarios, hidden Studio)
#        .\scripts\drivebench.ps1 -Scenarios RestStability,SuspensionDrop
#        .\scripts\drivebench.ps1 -Open                (visible Studio)
param(
	[string[]]$Scenarios = @(
		# Static checks (apps/demo-place/src/server/DriveStaticChecks.luau)
		"BaselineTrackCheck", "BaselineCarHealth",
		"Phase1CleanCarCheck", "Phase2ShapecastCheck", "Phase3TirePowertrainCheck",
		"Phase4SimcadeCheck", "Phase5MultiplayerCheck", "Phase6SdkCheck",
		# Maneuvers (apps/demo-place/src/server/DriveBench.luau MANEUVER_RUNNERS)
		"RestStability", "StraightAcceleration", "StepSteerLeftRight", "BrakeAndReverse",
		"BrakeAndSteer", "SuspensionDrop", "SuspensionBumps", "SuspensionSlope",
		"SurfaceGripComparison", "SeatEntryStability", "WheelJitterCheck",
		"HighDropNoPenetration", "HighSpeedWallImpact", "ObstacleCurbCheck",
		"ObstacleCoastNoBoost",
		# Budgets last, so it measures the whole run
		"ProfilerSanity"
	),
	[switch]$Open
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
umbilical test apps/demo-place/default.project.json $studioMode --script apps/demo-place/tests/edit_check.luau --playtest $json --json
exit $LASTEXITCODE
