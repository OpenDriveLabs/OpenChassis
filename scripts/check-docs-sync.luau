--!strict

local fs = require("@lune/fs")
local process = require("@lune/process")

local MAX_LINES_PER_MODULE = 300
local SOURCE_ROOTS = {
	"packages/physics/src",
	"packages/core/src",
	"packages/plugins",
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

local function field(name: string): string?
	return string.match(versionSource, "Version%." .. name .. "%s*=%s*(%d+)")
end
local fields = string.format("%s.%s.%s", field("MAJOR") or "?", field("MINOR") or "?", field("PATCH") or "?")
if string.match(version, "^%d+%.%d+%.%d+") == fields then
	pass("Version.MAJOR/MINOR/PATCH match " .. version)
else
	fail("Version.MAJOR/MINOR/PATCH (" .. fields .. ") do not match Version.STRING " .. version)
end

-- Skills live in .agents/skills (source) and are mirrored file-for-file to .claude/skills.
local SKILL_SOURCE = ".agents/skills"
local SKILL_MIRROR = ".claude/skills"

local function compareTree(sourceDir: string, mirrorDir: string)
	for _, entry in fs.readDir(sourceDir) do
		local sourcePath = sourceDir .. "/" .. entry
		local mirrorPath = mirrorDir .. "/" .. entry
		if fs.isDir(sourcePath) then
			if fs.isDir(mirrorPath) then
				compareTree(sourcePath, mirrorPath)
			else
				fail(mirrorPath .. " is missing (mirror of " .. sourcePath .. ")")
			end
		elseif not fs.isFile(mirrorPath) then
			fail(mirrorPath .. " is missing (mirror of " .. sourcePath .. ")")
		elseif fs.readFile(mirrorPath) ~= fs.readFile(sourcePath) then
			fail(mirrorPath .. " differs from " .. sourcePath)
		end
	end
	for _, entry in fs.readDir(mirrorDir) do
		if not fs.isDir(sourceDir .. "/" .. entry) and not fs.isFile(sourceDir .. "/" .. entry) then
			fail(mirrorDir .. "/" .. entry .. " has no source in " .. sourceDir)
		end
	end
end

local beforeSkillFailures = #failures
if not fs.isDir(SKILL_SOURCE) or not fs.isDir(SKILL_MIRROR) then
	fail("Both " .. SKILL_SOURCE .. " and " .. SKILL_MIRROR .. " must exist")
else
	for _, name in fs.readDir(SKILL_SOURCE) do
		if not fs.isFile(SKILL_SOURCE .. "/" .. name .. "/SKILL.md") then
			fail(SKILL_SOURCE .. "/" .. name .. " has no SKILL.md")
		end
	end
	compareTree(SKILL_SOURCE, SKILL_MIRROR)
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
