# Validates release artifacts, generates SHA256SUMS.txt, and optionally uploads/verifies via gh.
param(
	[string]$Folder = $PWD.Path,
	[string]$Tag = '',
	[string]$Repo = '',
	[string]$Sha = '',
	[switch]$WriteChecksums,
	[switch]$Upload
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$ReleaseFiles = @(
	'OpenChassis-Kit.rbxm',
	'OpenChassis.rbxm',
	'OpenChassis-TelemetryDashboard.rbxm',
	'OpenChassis-Ignition.rbxm',
	'OpenChassis-Demo.rbxl'
)

$TagPattern = '^v\d+\.\d+\.\d+(?:-(?:canary|alpha|beta|rc)\.[0-9A-Za-z.-]+)?$'

function Get-ArtifactDigest([string]$Path) {
	if (!(Test-Path -LiteralPath $Path -PathType Leaf)) {
		throw "Missing release artifact: $Path"
	}
	$item = Get-Item -LiteralPath $Path
	if ($item.Length -le 0) {
		throw "Empty release artifact: $Path"
	}
	return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

if ($Tag -ne '' -and $Tag -notmatch $TagPattern) {
	throw "Invalid release tag '$Tag'. Expected format vX.Y.Z or vX.Y.Z-<canary|alpha|beta|rc>.<seq>."
}
if ($Sha -ne '' -and $Sha -notmatch '^[0-9a-fA-F]{40}$') {
	throw "Invalid release commit SHA '$Sha'. Expected 40 hex characters."
}

$expected = [ordered]@{}
$lines = [Collections.Generic.List[string]]::new()
foreach ($name in $ReleaseFiles) {
	$full = Join-Path $Folder $name
	$hash = Get-ArtifactDigest $full
	$expected[$name] = $hash
	$lines.Add("$hash  $name")
}

$sumsPath = Join-Path $Folder 'SHA256SUMS.txt'
if ($WriteChecksums -or $Upload) {
	[IO.File]::WriteAllText($sumsPath, (($lines -join "`n") + "`n"), (New-Object Text.UTF8Encoding($false)))
	$sumsHash = Get-ArtifactDigest $sumsPath
	$expected['SHA256SUMS.txt'] = $sumsHash
	Write-Host "Wrote $sumsPath"
}

if (-not $Upload) {
	Write-Output ($expected | ConvertTo-Json -Compress)
	exit 0
}

if ($Repo -eq '' -or $Tag -eq '' -or $Sha -eq '') {
	throw 'Upload mode requires -Repo, -Tag, and -Sha.'
}

$allAssets = @($ReleaseFiles + 'SHA256SUMS.txt')
$releaseJson = (& gh api "repos/$Repo/releases/tags/$Tag" | Out-String)
if ($LASTEXITCODE -ne 0) { throw "Failed to query release $Tag in $Repo" }
$release = $releaseJson | ConvertFrom-Json
if ($release.tag_name -ne $Tag -or $release.draft) {
	throw "Expected a non-draft release for tag $Tag"
}

$commitJson = (& gh api "repos/$Repo/commits/refs/tags/$Tag" | Out-String)
if ($LASTEXITCODE -ne 0) { throw "Failed to resolve tag commit for $Tag" }
$commit = $commitJson | ConvertFrom-Json
if ($commit.sha.ToLowerInvariant() -ne $Sha.ToLowerInvariant()) {
	throw "Release tag $Tag moved (expected $Sha, got $($commit.sha))"
}

$existing = @{}
foreach ($asset in $release.assets) {
	if ($asset.state -eq 'uploaded') {
		$existing[$asset.name] = $asset
	}
}

foreach ($name in $allAssets) {
	$localHash = 'sha256:' + $expected[$name]
	if ($existing.ContainsKey($name)) {
		$remoteDigest = $existing[$name].digest
		if ($remoteDigest -and $remoteDigest.ToLowerInvariant() -ne $localHash) {
			throw "Remote artifact $name digest mismatch (expected $localHash, got $remoteDigest)"
		}
		Write-Host "Already uploaded and verified: $name"
		continue
	}
	$localPath = Join-Path $Folder $name
	& gh release upload $Tag $localPath --repo $Repo
	if ($LASTEXITCODE -ne 0) { throw "Failed to upload $name to $Tag" }
	Write-Host "Uploaded: $name"
}

# Download verification pass
$verifyJson = (& gh api "repos/$Repo/releases/tags/$Tag" | Out-String)
if ($LASTEXITCODE -ne 0) { throw "Failed to re-query release $Tag" }
$verifyRelease = $verifyJson | ConvertFrom-Json
$tmpDir = Join-Path ([IO.Path]::GetTempPath()) ('oc-verify-' + [guid]::NewGuid())
New-Item -ItemType Directory -Path $tmpDir | Out-Null
try {
	foreach ($name in $allAssets) {
		$match = $verifyRelease.assets | Where-Object { $_.name -eq $name -and $_.state -eq 'uploaded' } | Select-Object -First 1
		if (-not $match) { throw "Missing uploaded asset after sync: $name" }
		& gh release download $Tag --repo $Repo --pattern $name --dir $tmpDir --clobber
		if ($LASTEXITCODE -ne 0) { throw "Failed to download $name for verification" }
		$dlHash = Get-ArtifactDigest (Join-Path $tmpDir $name)
		if ($dlHash -ne $expected[$name]) {
			throw "Downloaded hash mismatch for $name (expected $($expected[$name]), got $dlHash)"
		}
	}
} finally {
	if (Test-Path -LiteralPath $tmpDir) {
		Remove-Item -LiteralPath $tmpDir -Recurse -Force
	}
}

Write-Host "Verified all $($allAssets.Count) release assets for $Tag."
Write-Output ($expected | ConvertTo-Json -Compress)
