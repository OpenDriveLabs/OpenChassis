--!strict

local Types = require("../Shared/Types")
local Version = require("../Shared/Version")

export type PhysicsModifiers = Types.PhysicsModifiers
export type PluginCleanup = Types.PluginCleanup
export type VehiclePlugin = Types.VehiclePlugin

local PluginRegistry = {}
local registered: { VehiclePlugin } = {}
local byId: { [string]: number } = {}

local function finiteOr(value: number, fallback: number): number
	if value ~= value or math.abs(value) == math.huge then
		return fallback
	end
	return value
end

function PluginRegistry.register(plugin: VehiclePlugin): (boolean, string?)
	if typeof(plugin.id) ~= "string" or #plugin.id == 0 then
		return false, "Plugin id must be a non-empty string"
	end
	if byId[plugin.id] ~= nil then
		return false, string.format("Duplicate plugin id '%s'", plugin.id)
	end
	if not Version.satisfiesMinVersion(plugin.minCoreVersion) then
		return false,
			string.format(
				"Plugin '%s' requires core version >= %s (current %s)",
				plugin.id,
				plugin.minCoreVersion,
				Version.STRING
			)
	end
	table.insert(registered, plugin)
	byId[plugin.id] = #registered
	return true, nil
end

function PluginRegistry.unregister(pluginId: string): boolean
	local idx = byId[pluginId]
	if idx == nil then
		return false
	end
	table.remove(registered, idx)
	table.clear(byId)
	for i, plugin in registered do
		byId[plugin.id] = i
	end
	return true
end

function PluginRegistry.getAll(): { VehiclePlugin }
	return table.clone(registered)
end

function PluginRegistry.clear()
	table.clear(registered)
	table.clear(byId)
end

function PluginRegistry.createCleanup(): PluginCleanup
	local items: { (() -> ()) | RBXScriptConnection } = {}
	local cleanup: PluginCleanup = {
		add = function(_self: PluginCleanup, taskItem: (() -> ()) | RBXScriptConnection)
			table.insert(items, taskItem)
		end,
		clean = function(_self: PluginCleanup)
			for i = #items, 1, -1 do
				local item = items[i]
				if typeof(item) == "function" then
					pcall(item)
				elseif typeof(item) == "RBXScriptConnection" then
					item:Disconnect()
				end
			end
			table.clear(items)
		end,
	}
	return cleanup
end

function PluginRegistry.resetModifiers(mods: PhysicsModifiers)
	mods.torqueMultiplier = 1
	mods.brakeBiasOffset = 0
	mods.rideHeightOffsetMeters = 0
	mods.extraForceWorld = nil
end

function PluginRegistry.clampModifiers(mods: PhysicsModifiers, maxExtraForceN: number)
	mods.torqueMultiplier = math.clamp(finiteOr(mods.torqueMultiplier, 1), 0.1, 2.0)
	mods.brakeBiasOffset = math.clamp(finiteOr(mods.brakeBiasOffset, 0), -0.25, 0.25)
	mods.rideHeightOffsetMeters = math.clamp(finiteOr(mods.rideHeightOffsetMeters, 0), -0.12, 0.12)

	local extra = mods.extraForceWorld
	if extra ~= nil then
		local fx = finiteOr(extra.x, 0)
		local fy = finiteOr(extra.y, 0)
		local fz = finiteOr(extra.z, 0)
		local maxForce = math.max(maxExtraForceN, 0)
		local mag = math.sqrt(fx * fx + fy * fy + fz * fz)
		if mag > maxForce and mag > 1e-6 then
			local scale = maxForce / mag
			mods.extraForceWorld = vector.create(fx * scale, fy * scale, fz * scale)
		elseif fx ~= extra.x or fy ~= extra.y or fz ~= extra.z then
			mods.extraForceWorld = vector.create(fx, fy, fz)
		end
	end
end

return table.freeze(PluginRegistry)
