--!strict

local ChassisInitializer = require("@self/ChassisInitializer")
local VehicleRegistry = require("./Shared/VehicleRegistry")

local Server = {}
local registry: VehicleRegistry.RegistryHandle? = nil
local running = false

function Server.start()
	if running then
		return
	end
	running = true

	local handle = VehicleRegistry.create()
	handle.onAdded(function(vehicle)
		return ChassisInitializer.initialize(vehicle.rig, vehicle.tune)
	end)
	handle.start()
	registry = handle
end

function Server.stop()
	if not running then
		return
	end
	running = false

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
