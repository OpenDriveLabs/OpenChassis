--!strict

local RunService = game:GetService("RunService")

local ChassisInitializer = require("@self/ChassisInitializer")
local NetworkRelay = require("@self/NetworkRelay")
local SuspensionRuntime = require("./Shared/SuspensionRuntime")
local Types = require("./Shared/Types")
local VehicleRegistry = require("./Shared/VehicleRegistry")

type SuspensionEntry = {
	model: Model,
	driveSeat: VehicleSeat,
	susState: SuspensionRuntime.SuspensionState,
}

local Server = {}
local registry: VehicleRegistry.RegistryHandle? = nil
local running = false
local preSimConn: RBXScriptConnection? = nil
local activeEntries: { [Model]: SuspensionEntry } = {}

function Server.start()
	if running then
		return
	end
	running = true
	NetworkRelay.start()

	local handle = VehicleRegistry.create()
	handle.onAdded(function(vehicle)
		local cleanupInit = ChassisInitializer.initialize(vehicle.rig, vehicle.tune)
		NetworkRelay.registerVehicle(vehicle.rig.model, vehicle.rig.driveSeat)
		local weightInst = vehicle.rig.body:FindFirstChild("#Weight")
		local weightBrick: BasePart = if weightInst ~= nil and weightInst:IsA("BasePart")
			then weightInst
			else vehicle.rig.driveSeat
		activeEntries[vehicle.rig.model] = {
			model = vehicle.rig.model,
			driveSeat = vehicle.rig.driveSeat,
			susState = SuspensionRuntime.create(vehicle.rig, vehicle.tune, weightBrick),
		}
		return function()
			activeEntries[vehicle.rig.model] = nil
			NetworkRelay.unregisterVehicle(vehicle.rig.model)
			cleanupInit()
		end
	end)
	handle.start()
	registry = handle

	preSimConn = RunService.PreSimulation:Connect(function(dtSim: number)
		local fixedDt = math.clamp(dtSim, 1 / 240, 1 / 20)
		for _, entry in activeEntries do
			if
				entry.driveSeat.Occupant == nil
				and entry.model:GetAttribute("OpenChassisInitialized") == true
			then
				SuspensionRuntime.step(entry.susState, fixedDt)
				SuspensionRuntime.stepParkedDamping(entry.susState, fixedDt)
			end
		end
	end)
end

function Server.stop()
	if not running then
		return
	end
	running = false

	if preSimConn ~= nil then
		preSimConn:Disconnect()
		preSimConn = nil
	end
	table.clear(activeEntries)

	if registry ~= nil then
		registry.stop()
		registry = nil
	end
	NetworkRelay.stop()
end

function Server.setCollisionMode(model: Model, mode: Types.CollisionMode)
	NetworkRelay.setCollisionMode(model, mode)
end

function Server.isRunning(): boolean
	return running
end

function Server.getRegistry(): VehicleRegistry.RegistryHandle?
	return registry
end

return table.freeze(Server)
