# Autonomous headless Bug Hunter & architecture invariant scanner.
# Usage: .\scripts\bug-hunt.ps1
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
Set-Location (Split-Path -Parent $PSScriptRoot)

$failures = [Collections.Generic.List[string]]::new()

function Add-Finding([string]$File, [int]$Line, [string]$Rule, [string]$Text) {
	$msg = "[FINDING] ${File}:${Line} ($Rule): $($Text.Trim())"
	Write-Host $msg
	$failures.Add($msg)
}

Write-Host '=== OpenChassis Autonomous Bug Hunter ==='

# 1. Static architecture & hot-path invariant scan
Write-Host '--> Scanning pure-physics & Luau invariants'
$luauFiles = Get-ChildItem -Path 'packages' -Recurse -Filter '*.luau' -File | Where-Object {
	$_.FullName -notmatch '\\tests\\'
}
foreach ($file in $luauFiles) {
	$rel = $file.FullName.Replace($PWD.Path + '\', '').Replace('\', '/')
	$lines = [IO.File]::ReadAllLines($file.FullName)
	if ($lines.Count -eq 0 -or $lines[0].Trim() -ne '--!strict') {
		Add-Finding $rel 1 'missing-strict' 'First line must be --!strict'
	}
	if ($rel.StartsWith('packages/physics/src/')) {
		$hasNative = ($lines.Count -ge 2 -and $lines[1].Trim() -eq '--!native')
		$hasOpt = ($lines.Count -ge 3 -and $lines[2].Trim() -eq '--!optimize 2')
		if (-not ($hasNative -and $hasOpt)) {
			Add-Finding $rel 1 'missing-native-opt' 'Physics modules must declare --!native and --!optimize 2'
		}
		for ($i = 0; $i -lt $lines.Count; $i++) {
			$line = $lines[$i]
			$code = ($line -split '--', 2)[0]
			if ($code -match '\b(game|workspace|Instance|script)\b|GetService') {
				Add-Finding $rel ($i + 1) 'roblox-leak' $line
			}
			if ($code -match '\bsetmetatable\s*\(') {
				Add-Finding $rel ($i + 1) 'hot-path-metatable' $line
			}
		}
	}
}

# 2. Fast static + Lune gate (includes BugHunterTests + VersionTests + PropertyTests)
Write-Host '--> Running fast quality gate & adversarial Lune suite'
& (Join-Path $PSScriptRoot 'check.ps1') -Fast
if ($LASTEXITCODE -ne 0) {
	$failures.Add('Fast quality gate / adversarial Lune suite failed')
}

if ($failures.Count -gt 0) {
	Write-Host "Bug Hunter found $($failures.Count) issue(s)."
	exit 1
}

Write-Host 'Bug Hunter passed: 0 static invariant violations, all stress tests green.'
exit 0
