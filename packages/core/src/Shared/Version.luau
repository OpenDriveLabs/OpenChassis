--!strict

export type Channel = "canary" | "alpha" | "beta" | "rc" | "stable"

export type SemVer = {
	major: number,
	minor: number,
	patch: number,
	prerelease: string?,
	channel: Channel,
	build: string?,
}

local CHANNEL_RANKS: { [string]: number } = {
	canary = 0,
	alpha = 1,
	beta = 2,
	rc = 3,
	stable = 4,
}

local Version = {}

-- Updated via `lune run scripts/set-version.luau --version X.Y.Z[-channel.seq]`.
-- scripts/check-docs-sync.luau verifies consistency with pesde.toml and CHANGELOG.md.
Version.MAJOR = 0
Version.MINOR = 9
Version.PATCH = 0
Version.PRERELEASE = "beta.1" :: string?
Version.CHANNEL = "beta" :: Channel
Version.BUILD = nil :: string?
Version.STRING = "0.9.0-beta.1"
Version.FULL = "0.9.0-beta.1"

local function inferChannel(prerelease: string?): Channel
	if prerelease == nil or prerelease == "" then
		return "stable"
	end
	local first = string.match(prerelease, "^([^%.]+)")
	if first == "canary" or first == "alpha" or first == "beta" or first == "rc" then
		return first :: Channel
	end
	return "canary"
end

function Version.channelRank(channel: Channel): number
	return CHANNEL_RANKS[channel] or 0
end

function Version.isPrerelease(): boolean
	return Version.PRERELEASE ~= nil and Version.PRERELEASE ~= ""
end

local function isValidIdentifiers(part: string): boolean
	if part == "" then
		return false
	end
	for segment in string.gmatch(part .. ".", "([^%.]*)%.") do
		if segment == "" or not string.match(segment, "^[0-9A-Za-z%-]+$") then
			return false
		end
	end
	return true
end

function Version.parse(raw: string): SemVer?
	if raw == "" then
		return nil
	end
	local stripped = if string.sub(raw, 1, 1) == "v" then string.sub(raw, 2) else raw
	local withoutBuild, buildPart = string.match(stripped, "^([^+]+)%+(.+)$")
	local mainPart = if withoutBuild ~= nil then withoutBuild else stripped
	if string.find(mainPart, "+", 1, true) ~= nil then
		return nil
	end
	if buildPart ~= nil and not isValidIdentifiers(buildPart) then
		return nil
	end

	local corePart, prereleasePart = string.match(mainPart, "^(%d+%.%d+%.%d+)%-(.+)$")
	if corePart == nil then
		if not string.match(mainPart, "^%d+%.%d+%.%d+$") then
			return nil
		end
		corePart = mainPart
	elseif prereleasePart ~= nil and not isValidIdentifiers(prereleasePart) then
		return nil
	end

	local majorStr, minorStr, patchStr = string.match(corePart :: string, "^(%d+)%.(%d+)%.(%d+)$")
	if majorStr == nil or minorStr == nil or patchStr == nil then
		return nil
	end

	local majorNum = tonumber(majorStr)
	local minorNum = tonumber(minorStr)
	local patchNum = tonumber(patchStr)
	if majorNum == nil or minorNum == nil or patchNum == nil then
		return nil
	end

	return {
		major = majorNum,
		minor = minorNum,
		patch = patchNum,
		prerelease = prereleasePart,
		channel = inferChannel(prereleasePart),
		build = buildPart,
	}
end

local function splitDots(text: string): { string }
	local parts: { string } = {}
	for segment in string.gmatch(text .. ".", "([^%.]*)%.") do
		table.insert(parts, segment)
	end
	return parts
end

local function compareIdentifiers(a: string, b: string): number
	local aParts = splitDots(a)
	local bParts = splitDots(b)
	local count = math.min(#aParts, #bParts)
	for i = 1, count do
		local pa = aParts[i]
		local pb = bParts[i]
		if pa ~= pb then
			if i == 1 then
				local ra = CHANNEL_RANKS[pa]
				local rb = CHANNEL_RANKS[pb]
				if ra ~= nil and rb ~= nil and ra ~= rb then
					return if ra < rb then -1 else 1
				end
			end
			local aIsNum = string.match(pa, "^%d+$") ~= nil
			local bIsNum = string.match(pb, "^%d+$") ~= nil
			if aIsNum and bIsNum then
				local na = tonumber(pa) :: number
				local nb = tonumber(pb) :: number
				if na ~= nb then
					return if na < nb then -1 else 1
				end
			elseif aIsNum then
				return -1
			elseif bIsNum then
				return 1
			else
				return if pa < pb then -1 else 1
			end
		end
	end
	if #aParts == #bParts then
		return 0
	end
	return if #aParts < #bParts then -1 else 1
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
	return compareIdentifiers(a.prerelease :: string, b.prerelease :: string)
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
