$ErrorActionPreference = "Stop"

Write-Host "==> OpenChassis Quality Gate" -ForegroundColor Cyan

function Invoke-GateStep {
	param(
		[string]$Name,
		[scriptblock]$Action
	)

	Write-Host "--> $Name" -ForegroundColor Yellow
	& $Action
	if ($LASTEXITCODE -ne 0) {
		Write-Host "FAILED: $Name (exit code $LASTEXITCODE)" -ForegroundColor Red
		exit $LASTEXITCODE
	}
	Write-Host "PASSED: $Name" -ForegroundColor Green
}

if (Get-Command stylua -ErrorAction SilentlyContinue) {
	Invoke-GateStep "StyLua format check" { stylua --check packages/physics packages/core packages/plugins apps/demo-place/src apps/demo-place/tests }
} else {
	Write-Host "SKIPPED: stylua not found (run 'rokit install')" -ForegroundColor DarkYellow
}

if (Get-Command selene -ErrorAction SilentlyContinue) {
	Invoke-GateStep "Selene lint" { selene packages/physics packages/core packages/plugins apps/demo-place/src apps/demo-place/tests }
} else {
	Write-Host "SKIPPED: selene not found (run 'rokit install')" -ForegroundColor DarkYellow
}

if (Get-Command luau-lsp -ErrorAction SilentlyContinue) {
	Invoke-GateStep "Luau LSP pure physics check" { luau-lsp analyze --platform=standard packages/physics/src }
	if (Get-Command umbilical -ErrorAction SilentlyContinue) {
		Invoke-GateStep "Umbilical sourcemap" { umbilical sourcemap apps/demo-place/default.project.json --absolute -o sourcemap.json }
		if (-not (Test-Path "globalTypes.d.luau")) {
			Invoke-GateStep "Download Roblox Luau definitions" {
				Invoke-WebRequest -UseBasicParsing -Uri "https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/main/scripts/globalTypes.d.luau" -OutFile "globalTypes.d.luau"
			}
		}
		Invoke-GateStep "Luau LSP strict analyze" { luau-lsp analyze --platform=roblox --definitions:@roblox=globalTypes.d.luau --sourcemap sourcemap.json packages/physics/src packages/core/src packages/plugins apps/demo-place/src apps/demo-place/tests }
	} else {
		Invoke-GateStep "Luau LSP strict analyze" { luau-lsp analyze packages/physics/src packages/core/src packages/plugins apps/demo-place/src apps/demo-place/tests }
	}
} else {
	Write-Host "SKIPPED: luau-lsp not found (run 'rokit install')" -ForegroundColor DarkYellow
}

if (Get-Command umbilical -ErrorAction SilentlyContinue) {
	Invoke-GateStep "Build OpenChassis.rbxm and telemetry dashboard .rbxm" {
		$buildDir = Join-Path ([IO.Path]::GetTempPath()) "openchassis-check-build"
		New-Item -ItemType Directory -Force $buildDir | Out-Null
		umbilical build default.project.json -o (Join-Path $buildDir "OpenChassis.rbxm")
		if ($LASTEXITCODE -eq 0) {
			umbilical build packages/plugins/telemetry-dashboard/default.project.json -o (Join-Path $buildDir "OpenChassis-TelemetryDashboard.rbxm")
		}
	}
}

if (Get-Command lune -ErrorAction SilentlyContinue) {
	Invoke-GateStep "Lune physics & harness tests" { lune run packages/physics/tests/run.luau }
	Invoke-GateStep "Docs, version & line-limit sync check" { lune run scripts/check-docs-sync.luau }
} else {
	Write-Host "SKIPPED: lune not found (run 'rokit install')" -ForegroundColor DarkYellow
}

Write-Host "==> Quality Gate Finished" -ForegroundColor Cyan
