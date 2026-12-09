--!strict

local fs = require("@lune/fs")
local process = require("@lune/process")

local MAX_LINES_PER_MODULE = 300
local SOURCE_ROOTS = {
	"packages/physics/src",
	"packages/core/src",
	"apps/demo-place/src",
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
pass("Version.luau = " .. version)

local pesdeText = fs.readFile("pesde.toml")
if string.find(pesdeText, 'version = "' .. version .. '"', 1, true) then
	pass("pesde.toml matches " .. version)
else
	fail("pesde.toml version does not match " .. version)
end

local readmeText = fs.readFile("README.md")
local badgeVersion = string.gsub(version, "%-", "--")
if
	string.find(readmeText, "[![Status: v" .. version .. "]", 1, true)
	and string.find(readmeText, "Status-v" .. badgeVersion .. "-", 1, true)
then
	pass("README.md status badge matches v" .. version)
else
	fail("README.md status badge does not match v" .. version)
end

-- Skills live in .agents/skills (source) and are mirrored byte-for-byte to .claude/skills.
local SKILL_SOURCE = ".agents/skills"
local SKILL_MIRROR = ".claude/skills"
local beforeSkillFailures = #failures
for _, name in fs.readDir(SKILL_SOURCE) do
	local sourcePath = SKILL_SOURCE .. "/" .. name .. "/SKILL.md"
	local mirrorPath = SKILL_MIRROR .. "/" .. name .. "/SKILL.md"
	if not fs.isFile(mirrorPath) then
		fail(mirrorPath .. " is missing (mirror of " .. sourcePath .. ")")
	elseif fs.readFile(mirrorPath) ~= fs.readFile(sourcePath) then
		fail(mirrorPath .. " differs from " .. sourcePath)
	end
end
for _, name in fs.readDir(SKILL_MIRROR) do
	if not fs.isDir(SKILL_SOURCE .. "/" .. name) then
		fail(SKILL_MIRROR .. "/" .. name .. " has no source in " .. SKILL_SOURCE)
	end
end
if #failures == beforeSkillFailures then
	pass(SKILL_MIRROR .. " mirrors " .. SKILL_SOURCE)
end

local changelogText = fs.readFile("CHANGELOG.md")
if string.find(changelogText, "## [" .. version .. "]", 1, true) then
	pass("CHANGELOG.md has section [" .. version .. "]")
else
	fail("CHANGELOG.md missing section [" .. version .. "]")
end

local beforeLineFailures = #failures
for _, root in SOURCE_ROOTS do
	checkLineLimits(root)
end
if #failures == beforeLineFailures then
	pass(string.format("All .luau modules in source roots <= %d lines", MAX_LINES_PER_MODULE))
end

if #failures > 0 then
	print(string.format("Docs/version/skills sync failed with %d error(s)", #failures))
	process.exit(1)
end

print("Docs/version sync verified.")
