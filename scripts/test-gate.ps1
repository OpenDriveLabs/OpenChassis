# Isolate failure tests from the developer's checkout and toolchain.
$ErrorActionPreference = 'Stop'
$pwsh = (Get-Process -Id $PID).Path
$tools = @('stylua','selene','luau-lsp','umbilical','lune')
$original = $env:Path
$python = & python -c 'import sys; print(sys.executable)'
if ($LASTEXITCODE -ne 0) { throw 'Missing python. Install Python 3.' }
$parent = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\','/')
$dir = Join-Path $parent ('openchassis-fixture-' + [guid]::NewGuid())
$gate = Join-Path $dir 'scripts/check.ps1'

function Assert-Blocked([string]$Expected) {
    $log = (& $pwsh -NoProfile -File $gate 2>&1 | Out-String)
    if ($LASTEXITCODE -eq 0 -or !$log.Contains($Expected) -or $log.Contains('"passed":true')) {
        throw "Gate did not block at '$Expected'. $log"
    }
    Write-Host "Blocked as expected ($Expected)"
}

try {
    $null = New-Item -ItemType Directory -Path (Split-Path $gate)
    Copy-Item "$PSScriptRoot/check.ps1" $gate
    Copy-Item "$PSScriptRoot/../rokit.toml" $dir
    $manifest = Get-Content "$dir/rokit.toml" -Raw
    # Windows CI uses independent executable stubs, never the installed tools.
    $env:Path = $dir
    $releaseTest = Join-Path $dir 'scripts/test_release_assets.py'
    $passing = @('import unittest', 'class T(unittest.TestCase):', '    def test(self): pass', 'unittest.main()')
    Set-Content $releaseTest $passing -Encoding ascii
    foreach ($tool in $tools) {
        Assert-Blocked "Missing $tool"
        $pin = [regex]::Match($manifest, '(?m)^' + $tool + '\s*=\s*"[^@]+@([^"]+)"').Groups[1].Value
        Set-Content "$dir/$tool.cmd" @('@echo off',"if ""%1""==""--version"" echo $pin","exit /b 0") -Encoding ascii
    }
    Assert-Blocked 'Missing python'
    Set-Content "$dir/python.cmd" @('@echo off', "`"$python`" %*") -Encoding ascii
    Set-Content $releaseTest ($passing -replace 'pass$', 'self.fail()') -Encoding ascii
    Assert-Blocked 'Release asset tests failed (exit 1)'
    Set-Content $releaseTest $passing -Encoding ascii
    $stub = Get-Content "$dir/selene.cmd"
    Set-Content "$dir/selene.cmd" (@('@echo off','if not "%1"=="--version" exit /b 17') + $stub) -Encoding ascii
    Assert-Blocked 'Lint failed (exit 17)'
    Set-Content "$dir/selene.cmd" $stub -Encoding ascii
    Assert-Blocked 'Missing or empty output'
} finally {
    $env:Path = $original
    if ((Split-Path $dir) -eq $parent -and (Split-Path $dir -Leaf) -match '^openchassis-fixture-[a-f0-9-]{36}$' -and (Test-Path -LiteralPath $dir)) {
        Remove-Item -LiteralPath $dir -Recurse -Force
    }
}

# Actions propagates the final negative fixture exit code unless we report success.
exit 0
