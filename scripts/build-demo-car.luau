--!strict

local fs = require("@lune/fs")
local roblox = require("@lune/roblox")

local INPUT_PATH = "apps/demo-place/assets/A-Chassis.1.7.2.rbxm"
local OUTPUT_PATH = "apps/demo-place/assets/DemoCar.rbxmx"

local models = roblox.deserializeModel(fs.readFile(INPUT_PATH))
assert(#models == 1, string.format("Expected 1 root model in %s, got %d", INPUT_PATH, #models))

local rawCar = models[1]
local tuneFolder = rawCar:FindFirstChild("A-Chassis Tune")
if tuneFolder ~= nil then
	tuneFolder:Destroy()
end

-- Build a clean Model without RobloxScript-only SourceAssetId or legacy tags
local cleanCar = roblox.Instance.new("Model")
cleanCar.Name = "DemoCar"
cleanCar.PrimaryPart = (rawCar :: any).PrimaryPart

for _, child in rawCar:GetChildren() do
	child.Parent = cleanCar
end

for _, descendant in cleanCar:GetDescendants() do
	if
		descendant:IsA("Script")
		or descendant:IsA("LocalScript")
		or descendant:IsA("ModuleScript")
	then
		error(string.format("Found leftover script inside DemoCar: %s", descendant:GetFullName()))
	end
end

cleanCar:AddTag("Vehicle")
cleanCar:SetAttribute("TuneId", "Default")

local serializedXml = roblox.serializeModel({ cleanCar }, true)
-- Strip RobloxScript-only SourceAssetId property so Umbilical plugin can apply cleanly
local strippedXml = string.gsub(serializedXml, '%s*<int64 name="SourceAssetId">[^<]*</int64>', "")
fs.writeFile(OUTPUT_PATH, strippedXml)

print(
	string.format(
		"[build-demo-car] Wrote %s (tag=Vehicle, TuneId=Default, hasTag=%s)",
		OUTPUT_PATH,
		tostring(cleanCar:HasTag("Vehicle"))
	)
)
