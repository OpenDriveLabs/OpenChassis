--!strict

export type SemVer = {
	major: number,
	minor: number,
	patch: number,
	prerelease: string?,
}

local Version = {}

-- Bumped by release-please on each release; scripts/check-docs-sync.luau keeps them consistent.
Version.MAJOR = 0 -- x-release-please-major
Version.MINOR = 8 -- x-release-please-minor
Version.PATCH = 0 -- x-release-please-patch
Version.PRERELEASE = nil :: string?
Version.STRING = "0.8.0" -- x-release-please-version

function Version.parse(raw: string): SemVer?
	local corePart, prereleasePart = string.match(raw, "^(%d+%.%d+%.%d+)%-?([%w%.%-]*)$")
	if corePart == nil then
		return nil
	end

	local majorStr, minorStr, patchStr = string.match(corePart, "^(%d+)%.(%d+)%.(%d+)$")
	if majorStr == nil or minorStr == nil or patchStr == nil then
		return nil
	end

	local majorNum = tonumber(majorStr)
	local minorNum = tonumber(minorStr)
	local patchNum = tonumber(patchStr)
	if majorNum == nil or minorNum == nil or patchNum == nil then
		return nil
	end

	local pre: string? = if prereleasePart ~= nil and prereleasePart ~= ""
		then prereleasePart
		else nil
	return {
		major = majorNum,
		minor = minorNum,
		patch = patchNum,
		prerelease = pre,
	}
end

function Version.compare(a: SemVer, b: SemVer): number
	if a.major ~= b.major then
		return if a.major < b.major then -1 else 1
	end
	if a.minor ~= b.minor then
		return if a.minor < b.minor then -1 else 1
	end
	if a.patch ~= b.patch then
		return if a.patch < b.patch then -1 else 1
	end

	if a.prerelease == nil and b.prerelease == nil then
		return 0
	end
	if a.prerelease == nil then
		return 1
	end
	if b.prerelease == nil then
		return -1
	end
	if a.prerelease == b.prerelease then
		return 0
	end

	return if (a.prerelease :: string) < (b.prerelease :: string) then -1 else 1
end

function Version.satisfiesMinVersion(minVersion: string): boolean
	local current = Version.parse(Version.STRING)
	local minimum = Version.parse(minVersion)
	if current == nil or minimum == nil then
		return false
	end

	return Version.compare(current, minimum) >= 0
end

return table.freeze(Version)
