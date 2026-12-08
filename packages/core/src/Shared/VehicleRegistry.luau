--!strict

local CollectionService = game:GetService("CollectionService")

local TuneTypes = require("./TuneTypes")
local Tunes = require("./Tunes")
local VehicleRig = require("./VehicleRig")

export type RegisteredVehicle = {
	rig: VehicleRig.ResolvedRig,
	tune: TuneTypes.VehicleTune,
	cleanupCallbacks: { () -> () },
}

export type AddedCallback = (vehicle: RegisteredVehicle) -> (() -> ())?
export type RemovedCallback = (model: Model) -> ()

export type RegistryHandle = {
	start: () -> (),
	stop: () -> (),
	isRunning: () -> boolean,
	onAdded: (callback: AddedCallback) -> (),
	onRemoved: (callback: RemovedCallback) -> (),
	get: (model: Model) -> RegisteredVehicle?,
	getAll: () -> { RegisteredVehicle },
	count: () -> number,
}

local VEHICLE_TAG = "Vehicle"
local RESOLVE_WARN_DELAY_SEC = 3

local VehicleRegistry = {}

function VehicleRegistry.create(): RegistryHandle
	local running = false
	local vehicles: { [Model]: RegisteredVehicle } = {}
	local addedCallbacks: { AddedCallback } = {}
	local removedCallbacks: { RemovedCallback } = {}
	local connections: { RBXScriptConnection } = {}
	local attributeConnections: { [Model]: RBXScriptConnection } = {}
	local pendingConnections: { [Model]: RBXScriptConnection } = {}

	local function clearPending(model: Model)
		local conn = pendingConnections[model]
		if conn then
			conn:Disconnect()
			pendingConnections[model] = nil
		end
	end

	local function unregisterModel(instance: Instance)
		if not instance:IsA("Model") then
			return
		end

		clearPending(instance)

		local attrConn = attributeConnections[instance]
		if attrConn then
			attrConn:Disconnect()
			attributeConnections[instance] = nil
		end

		local entry = vehicles[instance]
		if entry == nil then
			return
		end

		vehicles[instance] = nil
		for _, cleanup in entry.cleanupCallbacks do
			cleanup()
		end
		table.clear(entry.cleanupCallbacks)

		for _, cb in removedCallbacks do
			cb(instance)
		end
	end

	local function registerInstance(instance: Instance)
		if not instance:IsA("Model") or vehicles[instance] ~= nil then
			return
		end

		if not attributeConnections[instance] then
			attributeConnections[instance] = instance
				:GetAttributeChangedSignal("TuneId")
				:Connect(function()
					unregisterModel(instance)
					if running and CollectionService:HasTag(instance, VEHICLE_TAG) then
						registerInstance(instance)
					end
				end)
		end

		local rig, rigErr = VehicleRig.resolve(instance)
		if rig == nil then
			-- Children may still be replicating or streaming in; retry when descendants arrive
			if not pendingConnections[instance] then
				pendingConnections[instance] = instance.DescendantAdded:Connect(function()
					if running and CollectionService:HasTag(instance, VEHICLE_TAG) then
						registerInstance(instance)
					end
				end)
				task.delay(RESOLVE_WARN_DELAY_SEC, function()
					if
						running
						and vehicles[instance] == nil
						and instance.Parent ~= nil
						and CollectionService:HasTag(instance, VEHICLE_TAG)
					then
						local _, latestErr = VehicleRig.resolve(instance)
						warn(
							string.format(
								"[OpenChassis.VehicleRegistry] %s",
								tostring(latestErr or rigErr)
							)
						)
					end
				end)
			end
			return
		end

		clearPending(instance)

		local tune = Tunes.get(rig.tuneId)
		if tune == nil then
			warn(
				string.format(
					"[OpenChassis.VehicleRegistry] Unknown TuneId '%s' on '%s'",
					rig.tuneId,
					instance.Name
				)
			)
			return
		end

		local entry: RegisteredVehicle = {
			rig = rig,
			tune = tune,
			cleanupCallbacks = {},
		}
		vehicles[instance] = entry

		for _, cb in addedCallbacks do
			local cleanup = cb(entry)
			if cleanup ~= nil then
				table.insert(entry.cleanupCallbacks, cleanup)
			end
		end
	end

	local handle: RegistryHandle = {
		start = function()
			if running then
				return
			end
			running = true

			table.insert(
				connections,
				CollectionService:GetInstanceAddedSignal(VEHICLE_TAG)
					:Connect(function(inst: Instance)
						registerInstance(inst)
					end)
			)
			table.insert(
				connections,
				CollectionService:GetInstanceRemovedSignal(VEHICLE_TAG)
					:Connect(function(inst: Instance)
						unregisterModel(inst)
					end)
			)

			for _, tagged in CollectionService:GetTagged(VEHICLE_TAG) do
				registerInstance(tagged)
			end
		end,

		stop = function()
			if not running then
				return
			end
			running = false

			for _, conn in connections do
				conn:Disconnect()
			end
			table.clear(connections)

			for model, pendingConn in pendingConnections do
				pendingConn:Disconnect()
				pendingConnections[model] = nil
			end

			local existing: { Model } = {}
			for model in vehicles do
				table.insert(existing, model)
			end
			for _, model in existing do
				unregisterModel(model)
			end

			for model, attrConn in attributeConnections do
				attrConn:Disconnect()
				attributeConnections[model] = nil
			end
		end,

		isRunning = function(): boolean
			return running
		end,

		onAdded = function(callback: AddedCallback)
			table.insert(addedCallbacks, callback)
			for _, entry in vehicles do
				local cleanup = callback(entry)
				if cleanup ~= nil then
					table.insert(entry.cleanupCallbacks, cleanup)
				end
			end
		end,

		onRemoved = function(callback: RemovedCallback)
			table.insert(removedCallbacks, callback)
		end,

		get = function(model: Model): RegisteredVehicle?
			return vehicles[model]
		end,

		getAll = function(): { RegisteredVehicle }
			local list: { RegisteredVehicle } = {}
			for _, entry in vehicles do
				table.insert(list, entry)
			end
			return list
		end,

		count = function(): number
			local total = 0
			for _ in vehicles do
				total += 1
			end
			return total
		end,
	}

	return handle
end

return table.freeze(VehicleRegistry)
