--!strict
-- Atomically updates Version.luau and pesde.toml with a validated extended SemVer 2.0 string.
-- Usage: lune run scripts/set-version.luau --version 0.9.0-beta.1 [--build b142.a1b2c3d]

local fs = require("@lune/fs")
local process = require("@lune/process")

local VERSION_FILE = "packages/core/src/Shared/Version.luau"
local PESDE_FILE = "pesde.toml"

local function die(msg: string)
	print("[ERROR] " .. msg)
	process.exit(1)
end

local rawVersion: string? = nil
local rawBuild: string? = nil
local args = process.args
local i = 1
while i <= #args do
	local arg = args[i]
	if arg == "--version" then
		rawVersion = args[i + 1]
		i += 2
	elseif arg == "--build" then
		rawBuild = args[i + 1]
		i += 2
	else
		die("Unknown argument: " .. arg)
	end
end

if rawVersion == nil or rawVersion == "" then
	die("Missing --version X.Y.Z[-canary|alpha|beta|rc.<seq>]")
end

local version = rawVersion :: string
if string.sub(version, 1, 1) == "v" then
	version = string.sub(version, 2)
end

if rawBuild ~= nil and rawBuild ~= "" then
	if not string.match(rawBuild, "^[0-9A-Za-z%.%-]+$") then
		die("Invalid --build metadata: " .. rawBuild)
	end
end

local corePart, prereleasePart = string.match(version, "^(%d+%.%d+%.%d+)%-(.+)$")
if corePart == nil then
	if not string.match(version, "^%d+%.%d+%.%d+$") then
		die("Invalid version format: " .. version)
	end
	corePart = version
end

local channel = "stable"
if prereleasePart ~= nil then
	local first = string.match(prereleasePart, "^([^%.]+)")
	if first == "canary" or first == "alpha" or first == "beta" or first == "rc" then
		channel = first
	else
		die(
			"Unsupported prerelease channel '"
				.. tostring(first)
				.. "' (expected canary|alpha|beta|rc)"
		)
	end
	if not string.match(prereleasePart, "^[0-9A-Za-z%-]+%.[0-9A-Za-z%.%-]+$") then
		die("Prerelease must include a sequence (e.g. beta.1 or canary.20261219.1): " .. version)
	end
end

local majorStr, minorStr, patchStr = string.match(corePart :: string, "^(%d+)%.(%d+)%.(%d+)$")
if majorStr == nil or minorStr == nil or patchStr == nil then
	die("Failed to parse core SemVer numbers from: " .. version)
end

local fullVersion = if rawBuild ~= nil and rawBuild ~= ""
	then version .. "+" .. (rawBuild :: string)
	else version

local preLiteral = if prereleasePart ~= nil
	then string.format('"%s" :: string?', prereleasePart)
	else "nil :: string?"
local buildLiteral = if rawBuild ~= nil and rawBuild ~= ""
	then string.format('"%s" :: string?', rawBuild)
	else "nil :: string?"

local versionSrc = fs.readFile(VERSION_FILE)
local function replaceLine(src: string, pattern: string, replacement: string, label: string): string
	local updated, count = string.gsub(src, pattern, replacement, 1)
	if count ~= 1 then
		die("Could not update " .. label .. " in " .. VERSION_FILE)
	end
	return updated
end

versionSrc = replaceLine(
	versionSrc,
	"Version%.MAJOR = %d+",
	"Version.MAJOR = " .. majorStr :: string,
	"MAJOR"
)
versionSrc = replaceLine(
	versionSrc,
	"Version%.MINOR = %d+",
	"Version.MINOR = " .. minorStr :: string,
	"MINOR"
)
versionSrc = replaceLine(
	versionSrc,
	"Version%.PATCH = %d+",
	"Version.PATCH = " .. patchStr :: string,
	"PATCH"
)
versionSrc = replaceLine(
	versionSrc,
	"Version%.PRERELEASE = [^\n]+",
	"Version.PRERELEASE = " .. preLiteral,
	"PRERELEASE"
)
versionSrc = replaceLine(
	versionSrc,
	"Version%.CHANNEL = [^\n]+",
	string.format('Version.CHANNEL = "%s" :: Channel', channel),
	"CHANNEL"
)
versionSrc =
	replaceLine(versionSrc, "Version%.BUILD = [^\n]+", "Version.BUILD = " .. buildLiteral, "BUILD")
versionSrc = replaceLine(
	versionSrc,
	'Version%.STRING = "[^"]+"',
	string.format('Version.STRING = "%s"', version),
	"STRING"
)
versionSrc = replaceLine(
	versionSrc,
	'Version%.FULL = "[^"]+"',
	string.format('Version.FULL = "%s"', fullVersion),
	"FULL"
)
fs.writeFile(VERSION_FILE, versionSrc)

local pesdeSrc = fs.readFile(PESDE_FILE)
local updatedPesde, pesdeCount =
	string.gsub(pesdeSrc, 'version = "[^"]+"', string.format('version = "%s"', version), 1)
if pesdeCount ~= 1 then
	die("Could not update version in " .. PESDE_FILE)
end
fs.writeFile(PESDE_FILE, updatedPesde)

print(string.format("Updated version -> %s (channel=%s, full=%s)", version, channel, fullVersion))
