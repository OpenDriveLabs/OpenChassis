--!strict

local fs = require("@lune/fs")
local process = require("@lune/process")

local MAX_LINES_PER_MODULE = 300
local SOURCE_ROOTS = {
	"packages/physics/src",
	"packages/core/src",
	"packages/kit/src",
	"packages/plugins",
	"apps/demo-place/src",
}

local VALID_CHANNELS: { [string]: boolean } = {
	canary = true,
	alpha = true,
	beta = true,
	rc = true,
	stable = true,
}

local failures: { string } = {}

local function fail(message: string)
	table.insert(failures, message)
	print("[FAIL] " .. message)
end

local function pass(message: string)
	print("[PASS] " .. message)
end

local function countLines(text: string): number
	if text == "" then
		return 0
	end
	local count = 1
	for _ in string.gmatch(text, "\n") do
		count += 1
	end
	return count
end

local function checkLineLimits(dirPath: string)
	for _, entry in fs.readDir(dirPath) do
		local fullPath = dirPath .. "/" .. entry
		if fs.isDir(fullPath) then
			checkLineLimits(fullPath)
		elseif string.sub(entry, -5) == ".luau" then
			local lines = countLines(fs.readFile(fullPath))
			if lines > MAX_LINES_PER_MODULE then
				fail(
					string.format("%s has %d lines (max %d)", fullPath, lines, MAX_LINES_PER_MODULE)
				)
			end
		end
	end
end

local versionSource = fs.readFile("packages/core/src/Shared/Version.luau")
local version = string.match(versionSource, 'Version%.STRING%s*=%s*"([^"]+)"')
if version == nil or not string.match(version, "^%d+%.%d+%.%d+") then
	fail("Could not parse Version.STRING from packages/core/src/Shared/Version.luau")
	process.exit(1)
end
local coreVersion = string.match(version, "^(%d+%.%d+%.%d+)") :: string
pass("Version.luau = " .. version)

local channel = string.match(versionSource, 'Version%.CHANNEL%s*=%s*"([^"]+)"')
if channel == nil or not VALID_CHANNELS[channel] then
	fail("Invalid or missing Version.CHANNEL: " .. tostring(channel))
else
	pass("Version.CHANNEL = " .. channel)
end

local pesdeText = fs.readFile("pesde.toml")
if string.find(pesdeText, 'version = "' .. version .. '"', 1, true) then
	pass("pesde.toml matches " .. version)
else
	fail("pesde.toml version does not match " .. version)
end

local function field(name: string): string?
	return string.match(versionSource, "Version%." .. name .. "%s*=%s*(%d+)")
end
local fields =
	string.format("%s.%s.%s", field("MAJOR") or "?", field("MINOR") or "?", field("PATCH") or "?")
if coreVersion == fields then
	pass("Version.MAJOR/MINOR/PATCH match " .. version)
else
	fail("Version.MAJOR/MINOR/PATCH (" .. fields .. ") do not match Version.STRING " .. version)
end

-- Validate Antigravity-native skills under .agents/skills (no duplicate mirrors).
local SKILL_ROOT = ".agents/skills"
local beforeSkillFailures = #failures
if not fs.isDir(SKILL_ROOT) then
	fail(SKILL_ROOT .. " directory is missing")
else
	for _, name in fs.readDir(SKILL_ROOT) do
		local skillFile = SKILL_ROOT .. "/" .. name .. "/SKILL.md"
		if not fs.isFile(skillFile) then
			fail(skillFile .. " is missing")
		else
			local content = fs.readFile(skillFile)
			if
				not string.match(content, "^%-%-%-\r?\n.-name:%s*[%w%-]+")
				or not string.find(content, "description:", 1, true)
			then
				fail(skillFile .. " is missing required YAML frontmatter (name/description)")
			end
		end
	end
end
if fs.isDir(".claude") then
	fail(".claude directory must not exist; Antigravity uses .agents/ as the single source")
end
if #failures == beforeSkillFailures then
	pass(SKILL_ROOT .. " skills valid (single source of truth)")
end

local changelogText = fs.readFile("CHANGELOG.md")
local isPrerelease = channel ~= "stable"
if
	string.find(changelogText, "## [" .. version .. "]", 1, true)
	or string.find(changelogText, "## [" .. coreVersion .. "]", 1, true)
	or (isPrerelease and string.find(changelogText, "## [Unreleased]", 1, true))
then
	pass("CHANGELOG.md covers " .. version)
else
	fail("CHANGELOG.md missing section [" .. version .. "]")
end

-- Verify relative links in docs/index.md exist on disk.
local beforeLinkFailures = #failures
local indexText = fs.readFile("docs/index.md")
for link in string.gmatch(indexText, "%(%.?/([^%)]+%.md)%)") do
	if not string.match(link, "^https?://") then
		local clean = string.match(link, "^([^#]+)") or link
		if not fs.isFile("docs/" .. clean) then
			fail("docs/index.md broken link: docs/" .. clean)
		end
	end
end
if #failures == beforeLinkFailures then
	pass("docs/index.md relative links verified")
end

local beforeLineFailures = #failures
for _, root in SOURCE_ROOTS do
	if not fs.isDir(root) then
		fail("Source root missing: " .. root)
	else
		checkLineLimits(root)
	end
end
if #failures == beforeLineFailures then
	pass(string.format("All .luau modules in source roots <= %d lines", MAX_LINES_PER_MODULE))
end

if #failures > 0 then
	print(string.format("Docs/version/skills sync failed with %d error(s)", #failures))
	process.exit(1)
end

print("Docs/version sync verified.")
