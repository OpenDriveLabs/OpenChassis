# Offline unit tests for scripts/release-assets.ps1 (zero Python, zero network).
$ErrorActionPreference = 'Stop'
$pwsh = (Get-Process -Id $PID).Path
$script = Join-Path $PSScriptRoot 'release-assets.ps1'
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('oc-release-test-' + [guid]::NewGuid())

$files = @(
	'OpenChassis-Kit.rbxm',
	'OpenChassis.rbxm',
	'OpenChassis-TelemetryDashboard.rbxm',
	'OpenChassis-Ignition.rbxm',
	'OpenChassis-Demo.rbxl'
)

function Assert-Fails([string[]]$ScriptArgs, [string]$Expected) {
	$prev = $ErrorActionPreference
	$ErrorActionPreference = 'Continue'
	try {
		$output = (& $pwsh -NoProfile -File $script @ScriptArgs 2>&1 | Out-String)
	} finally {
		$ErrorActionPreference = $prev
	}
	if ($LASTEXITCODE -eq 0 -or !$output.Contains($Expected)) {
		throw "Expected failure containing '$Expected'. Exit=$LASTEXITCODE Output=$output"
	}
	Write-Host "Rejected as expected: $Expected"
}

try {
	New-Item -ItemType Directory -Path $tmp | Out-Null

	# Missing artifact
	Assert-Fails @('-Folder', $tmp, '-Tag', 'v1.0.0') 'Missing release artifact'

	# Populate all 5 artifacts
	foreach ($f in $files) {
		[IO.File]::WriteAllText((Join-Path $tmp $f), "sample-$f-content")
	}

	# Invalid tags
	Assert-Fails @('-Folder', $tmp, '-Tag', '1.0.0') 'Invalid release tag'
	Assert-Fails @('-Folder', $tmp, '-Tag', 'v1.0.0-nightly.1') 'Invalid release tag'
	Assert-Fails @('-Folder', $tmp, '-Tag', 'v1.0.0', '-Sha', 'abc123') 'Invalid release commit SHA'

	# Valid channel tags + checksum generation
	foreach ($tag in @('v0.9.0-canary.20261219.1', 'v0.9.0-alpha.1', 'v0.9.0-beta.2', 'v1.0.0-rc.1', 'v1.0.0')) {
		$json = (& $pwsh -NoProfile -File $script -Folder $tmp -Tag $tag -WriteChecksums | Out-String).Trim()
		if ($LASTEXITCODE -ne 0) { throw "Valid tag $tag failed: $json" }
		$obj = ($json -split "`n")[-1] | ConvertFrom-Json
		if (!$obj.'OpenChassis-Kit.rbxm' -or !$obj.'OpenChassis-Ignition.rbxm' -or !$obj.'SHA256SUMS.txt') {
			throw "Missing checksums in output for $tag"
		}
	}

	$sums = Get-Content (Join-Path $tmp 'SHA256SUMS.txt')
	if ($sums.Count -ne 5) { throw "Expected 5 checksum lines, got $($sums.Count)" }

	# Empty artifact check
	[IO.File]::WriteAllBytes((Join-Path $tmp 'OpenChassis-Kit.rbxm'), @())
	Assert-Fails @('-Folder', $tmp, '-Tag', 'v1.0.0') 'Empty release artifact'

	Write-Host 'Release asset script tests passed.'
} finally {
	if (Test-Path -LiteralPath $tmp) {
		Remove-Item -LiteralPath $tmp -Recurse -Force
	}
}
exit 0
