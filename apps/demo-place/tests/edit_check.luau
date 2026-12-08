--!strict

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local openChassis = ReplicatedStorage:FindFirstChild("OpenChassis")
assert(openChassis ~= nil, "Missing ReplicatedStorage.OpenChassis")
assert(openChassis:FindFirstChild("Physics") ~= nil, "Missing OpenChassis.Physics")
assert(openChassis:FindFirstChild("Core") ~= nil, "Missing OpenChassis.Core")

local serverFolder = ServerScriptService:FindFirstChild("OpenChassisServer")
assert(serverFolder ~= nil, "Missing ServerScriptService.OpenChassisServer")
assert(serverFolder:FindFirstChild("Bootstrap") ~= nil, "Missing server Bootstrap")

local starterScripts = StarterPlayer:FindFirstChild("StarterPlayerScripts")
assert(starterScripts ~= nil, "Missing StarterPlayerScripts")
local clientFolder = starterScripts:FindFirstChild("OpenChassisClient")
assert(clientFolder ~= nil, "Missing StarterPlayerScripts.OpenChassisClient")
assert(clientFolder:FindFirstChild("Bootstrap") ~= nil, "Missing client Bootstrap")

local vehicles = Workspace:FindFirstChild("Vehicles")
assert(vehicles ~= nil, "Missing Workspace.Vehicles")
local demoCar = vehicles:FindFirstChild("DemoCar")
assert(demoCar ~= nil, "Missing Workspace.Vehicles.DemoCar")
assert(
	CollectionService:HasTag(demoCar, "Vehicle"),
	"DemoCar missing CollectionService 'Vehicle' tag"
)
assert(demoCar:GetAttribute("TuneId") == "Default", "DemoCar missing TuneId='Default' attribute")

for _, descendant in demoCar:GetDescendants() do
	assert(
		not descendant:IsA("LuaSourceContainer"),
		string.format("DemoCar must have zero scripts, found: %s", descendant:GetFullName())
	)
end

return "edit_check ok"
