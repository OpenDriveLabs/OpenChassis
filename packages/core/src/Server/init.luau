--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Physics = require(ReplicatedStorage.OpenChassis.Physics)
local FixedTimestep = Physics.FixedTimestep

local ChassisInitializer = require("@self/ChassisInitializer")
local SuspensionRuntime = require("./Shared/SuspensionRuntime")
local VehicleRegistry = require("./Shared/VehicleRegistry")

type SuspensionEntry = {
	model: Model,
	driveSeat: VehicleSeat,
	susState: SuspensionRuntime.SuspensionState,
	timestep: Physics.AccumulatorState,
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

	local handle = VehicleRegistry.create()
	handle.onAdded(function(vehicle)
		local cleanupInit = ChassisInitializer.initialize(vehicle.rig, vehicle.tune)
		local weightInst = vehicle.rig.body:FindFirstChild("#Weight")
		local weightBrick: BasePart = if weightInst ~= nil and weightInst:IsA("BasePart")
			then weightInst
			else vehicle.rig.driveSeat
		activeEntries[vehicle.rig.model] = {
			model = vehicle.rig.model,
			driveSeat = vehicle.rig.driveSeat,
			susState = SuspensionRuntime.create(vehicle.rig, vehicle.tune, weightBrick),
			timestep = FixedTimestep.create(),
		}
		return function()
			activeEntries[vehicle.rig.model] = nil
			cleanupInit()
		end
	end)
	handle.start()
	registry = handle

	local stepConfig = Physics.DEFAULT_TIMESTEP
	preSimConn = RunService.PreSimulation:Connect(function(dtSim: number)
		for _, entry in activeEntries do
			if
				entry.driveSeat.Occupant == nil
				and entry.model:GetAttribute("OpenChassisInitialized") == true
			then
				FixedTimestep.advance(entry.timestep, stepConfig, dtSim, function(fixedDt: number)
					SuspensionRuntime.step(entry.susState, fixedDt)
					SuspensionRuntime.stepParkedDamping(entry.susState, fixedDt)
				end)
			else
				FixedTimestep.reset(entry.timestep)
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
end

function Server.isRunning(): boolean
	return running
end

function Server.getRegistry(): VehicleRegistry.RegistryHandle?
	return registry
end

return table.freeze(Server)
