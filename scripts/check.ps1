# Unified local & CI quality gate (zero Python required).
# Usage: .\scripts\check.ps1        (full gate + builds all 5 release artifacts)
#        .\scripts\check.ps1 -Fast  (inner-loop ~2s: format, lint, types, tests, docs)
param(
	[switch]$Fast
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
Set-Location (Split-Path -Parent $PSScriptRoot)

$definitionsRevision = '0de6a18a0259de9596264e925c1bb4e12ad754e8'
$definitionsHash = 'ca53b8cb9bf82d66690805b5d3bbd8e04d684cef3fe544e1becd061a64ca3ab0'
$roots = @('packages/physics','packages/core','packages/kit','packages/plugins','apps/demo-place/src','apps/demo-place/release','apps/demo-place/tests')
$completed = [Collections.Generic.List[string]]::new()

function Invoke-GateStep([string]$Name, [scriptblock]$Action) {
	Write-Host "--> $Name"
	& $Action
	if ($LASTEXITCODE -ne 0) { throw "$Name failed (exit $LASTEXITCODE)" }
	$completed.Add($Name)
}

function Assert-OutputFile([string]$Path) {
	if (!(Test-Path -LiteralPath $Path -PathType Leaf) -or (Get-Item -LiteralPath $Path).Length -eq 0) {
		throw "Missing or empty output $Path"
	}
}

function Assert-Toolchain {
	$manifest = Get-Content -LiteralPath 'rokit.toml' -Raw
	foreach ($tool in 'stylua','selene','luau-lsp','umbilical','lune') {
		if (!(Get-Command $tool -CommandType Application -ErrorAction SilentlyContinue)) {
			throw "Missing $tool. Run rokit install."
		}
		if ($manifest -notmatch "(?m)^$tool\s*=\s*`"[^@]+@([^`"]+)`"") { throw "Missing $tool pin" }
		$expected = $Matches[1]
		$version = (& $tool --version | Out-String).Trim()
		if ($LASTEXITCODE -ne 0 -or ($version -split '\s+')[-1] -ne $expected) {
			throw "Expected $tool $expected, got '$version'. Run rokit install."
		}
		Write-Host "$tool $expected"
	}
}

function Get-VerifiedDefinitions([string]$TargetPath) {
	$cacheDir = Join-Path $PWD '.cache'
	$cached = Join-Path $cacheDir 'globalTypes.d.luau'
	$legacyCached = Join-Path $PWD 'globalTypes.d.luau'
	if ((Test-Path -LiteralPath $cached -PathType Leaf) -and
		(Get-FileHash -LiteralPath $cached -Algorithm SHA256).Hash -eq $definitionsHash) {
		Copy-Item -LiteralPath $cached -Destination $TargetPath
	} elseif ((Test-Path -LiteralPath $legacyCached -PathType Leaf) -and
		(Get-FileHash -LiteralPath $legacyCached -Algorithm SHA256).Hash -eq $definitionsHash) {
		Copy-Item -LiteralPath $legacyCached -Destination $TargetPath
	} else {
		$uri = "https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/$definitionsRevision/scripts/globalTypes.d.luau"
		Invoke-WebRequest -UseBasicParsing -Uri $uri -OutFile $TargetPath -TimeoutSec 60
		if ((Get-FileHash -LiteralPath $TargetPath -Algorithm SHA256).Hash -eq $definitionsHash) {
			New-Item -ItemType Directory -Force -Path $cacheDir | Out-Null
			Copy-Item -LiteralPath $TargetPath -Destination $cached -Force
		}
	}
	Assert-OutputFile $TargetPath
	if ((Get-FileHash -LiteralPath $TargetPath -Algorithm SHA256).Hash -ne $definitionsHash) {
		throw 'Luau definitions checksum mismatch'
	}
}

$tmp = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\','/')
$build = Join-Path $tmp ('openchassis-check-' + [guid]::NewGuid())
$definitions = Join-Path $build 'globalTypes.d.luau'
$map = Join-Path $build 'sourcemap.json'
$passed = $false
try {
	$null = New-Item -ItemType Directory -Path $build
	Assert-Toolchain
	Invoke-GateStep 'Format' { stylua --check @roots }
	Invoke-GateStep 'Lint' { selene @roots }
	Invoke-GateStep 'Physics types' { luau-lsp analyze --platform=standard packages/physics/src }
	Invoke-GateStep 'Sourcemap' { umbilical sourcemap apps/demo-place/default.project.json --absolute -o $map }
	Assert-OutputFile $map
	Get-VerifiedDefinitions $definitions
	Invoke-GateStep 'Roblox types' {
		luau-lsp analyze --platform=roblox "--definitions:@roblox=$definitions" --sourcemap $map packages/physics/src packages/core/src packages/kit/src packages/plugins apps/demo-place/src apps/demo-place/tests
	}
	$releaseMap = Join-Path $build 'release-sourcemap.json'
	Invoke-GateStep 'Release sourcemap' { umbilical sourcemap apps/demo-place/release.project.json --absolute -o $releaseMap }
	Assert-OutputFile $releaseMap
	Invoke-GateStep 'Release types' {
		luau-lsp analyze --platform=roblox "--definitions:@roblox=$definitions" --sourcemap $releaseMap apps/demo-place/release packages/kit/src
	}
	if (-not $Fast) {
		$artifacts = @(
			@{ Project = 'kit.project.json'; Output = 'OpenChassis-Kit.rbxm' },
			@{ Project = 'default.project.json'; Output = 'OpenChassis.rbxm' },
			@{ Project = 'packages/plugins/telemetry-dashboard/default.project.json'; Output = 'OpenChassis-TelemetryDashboard.rbxm' },
			@{ Project = 'packages/plugins/ignition/default.project.json'; Output = 'OpenChassis-Ignition.rbxm' },
			@{ Project = 'apps/demo-place/release.project.json'; Output = 'OpenChassis-Demo.rbxl' }
		)
		foreach ($artifact in $artifacts) {
			$out = Join-Path $build $artifact.Output
			Invoke-GateStep "Build $($artifact.Output)" { umbilical build $artifact.Project -o $out }
			Assert-OutputFile $out
		}
		$starterOut = Join-Path $build 'OpenChassis-StarterPlugin.rbxm'
		Invoke-GateStep 'Build starter-template' { umbilical build 'packages/plugins/starter-template/default.project.json' -o $starterOut }
		Assert-OutputFile $starterOut
	}
	Invoke-GateStep 'Lune tests' { lune run packages/physics/tests/run.luau }
	Invoke-GateStep 'Docs and versions' { lune run scripts/check-docs-sync.luau }
	$passed = $true
} finally {
	Write-Host (@{ passed = $passed; fast = [bool]$Fast; completed = $completed; definitions = $definitionsRevision } | ConvertTo-Json -Compress)
	if ((Split-Path $build) -eq $tmp -and (Split-Path $build -Leaf) -match '^openchassis-check-[a-f0-9-]{36}$' -and (Test-Path -LiteralPath $build)) {
		Remove-Item -LiteralPath $build -Recurse -Force
	}
}
