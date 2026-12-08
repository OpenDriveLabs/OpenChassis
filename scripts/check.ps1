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
	Invoke-GateStep "StyLua format check" { stylua --check packages }
} else {
	Write-Host "SKIPPED: stylua not found (run 'rokit install')" -ForegroundColor DarkYellow
}

if (Get-Command selene -ErrorAction SilentlyContinue) {
	Invoke-GateStep "Selene lint" { selene packages }
} else {
	Write-Host "SKIPPED: selene not found (run 'rokit install')" -ForegroundColor DarkYellow
}

if (Get-Command luau-lsp -ErrorAction SilentlyContinue) {
	Invoke-GateStep "Luau LSP pure physics check" { luau-lsp analyze --platform=standard packages/physics/src }
	if (Get-Command rojo -ErrorAction SilentlyContinue) {
		Invoke-GateStep "Rojo sourcemap" { rojo sourcemap apps/demo-place/default.project.json --output sourcemap.json }
		Invoke-GateStep "Luau LSP strict analyze" { luau-lsp analyze --platform=roblox --sourcemap sourcemap.json packages/physics/src packages/core/src }
	} else {
		Invoke-GateStep "Luau LSP strict analyze" { luau-lsp analyze packages/physics/src packages/core/src }
	}
} else {
	Write-Host "SKIPPED: luau-lsp not found (run 'rokit install')" -ForegroundColor DarkYellow
}

if (Get-Command lune -ErrorAction SilentlyContinue) {
	Invoke-GateStep "Lune physics tests" { lune run packages/physics/tests/run.luau }
} else {
	Write-Host "SKIPPED: lune not found (run 'rokit install')" -ForegroundColor DarkYellow
}

Write-Host "==> Quality Gate Finished" -ForegroundColor Cyan
