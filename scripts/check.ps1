# The local and hosted gates deliberately share this entry point.
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
Set-Location (Split-Path -Parent $PSScriptRoot)
$definitionsRevision = '0de6a18a0259de9596264e925c1bb4e12ad754e8'
$definitionsHash = 'ca53b8cb9bf82d66690805b5d3bbd8e04d684cef3fe544e1becd061a64ca3ab0'
$roots = @('packages/physics','packages/core','packages/plugins','apps/demo-place/src','apps/demo-place/tests')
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
    if (!(Get-Command python -CommandType Application -ErrorAction SilentlyContinue)) {
        throw 'Missing python. Install Python 3.'
    }
}

function Get-VerifiedDefinitions {
    $cached = Join-Path $PWD 'globalTypes.d.luau'
    if ((Test-Path -LiteralPath $cached -PathType Leaf) -and
        (Get-FileHash -LiteralPath $cached -Algorithm SHA256).Hash -eq $definitionsHash) {
        Copy-Item -LiteralPath $cached -Destination $definitions
    } else {
        $uri = "https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/$definitionsRevision/scripts/globalTypes.d.luau"
        Invoke-WebRequest -UseBasicParsing -Uri $uri -OutFile $definitions -TimeoutSec 60
    }
    Assert-OutputFile $definitions
    if ((Get-FileHash -LiteralPath $definitions -Algorithm SHA256).Hash -ne $definitionsHash) {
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
    Invoke-GateStep 'Release asset tests' { python -B scripts/test_release_assets.py }
    Invoke-GateStep 'Format' { stylua --check @roots }
    Invoke-GateStep 'Lint' { selene @roots }
    Invoke-GateStep 'Physics types' { luau-lsp analyze --platform=standard packages/physics/src }
    Invoke-GateStep 'Sourcemap' { umbilical sourcemap apps/demo-place/default.project.json --absolute -o $map }
    Assert-OutputFile $map
    Get-VerifiedDefinitions
    Invoke-GateStep 'Roblox types' {
        luau-lsp analyze --platform=roblox "--definitions:@roblox=$definitions" --sourcemap $map packages/physics/src packages/core/src packages/plugins apps/demo-place/src apps/demo-place/tests
    }
    foreach ($project in 'default.project.json','packages/plugins/telemetry-dashboard/default.project.json') {
        $name = if ($project -eq 'default.project.json') { 'OpenChassis' } else { 'OpenChassis-TelemetryDashboard' }
        $out = Join-Path $build "$name.rbxm"
        Invoke-GateStep "Build $name" { umbilical build $project -o $out }
        Assert-OutputFile $out
    }
    Invoke-GateStep 'Lune tests' { lune run packages/physics/tests/run.luau }
    Invoke-GateStep 'Docs and versions' { lune run scripts/check-docs-sync.luau }
    $passed = $true
} finally {
    Write-Host (@{passed=$passed; completed=$completed; definitions=$definitionsRevision} | ConvertTo-Json -Compress)
    if ((Split-Path $build) -eq $tmp -and (Split-Path $build -Leaf) -match '^openchassis-check-[a-f0-9-]{36}$' -and (Test-Path -LiteralPath $build)) {
        Remove-Item -LiteralPath $build -Recurse -Force
    }
}
