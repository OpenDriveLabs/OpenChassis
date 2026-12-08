--!strict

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
assert(
	vehicles:FindFirstChild("A-Chassis-1.7.2") ~= nil,
	"Missing Workspace.Vehicles.A-Chassis-1.7.2"
)

return "edit_check ok"
