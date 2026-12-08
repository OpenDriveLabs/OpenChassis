--!strict

local DefaultTune = require("@self/Default")
local TuneTypes = require("./TuneTypes")

export type VehicleTune = TuneTypes.VehicleTune

local registry: { [string]: VehicleTune } = {
	Default = DefaultTune,
}

local Tunes = {}

function Tunes.validate(tune: VehicleTune): (boolean, string?)
	if tune.Weight <= 0 then
		return false, "Tune.Weight must be > 0"
	end
	if #tune.WeightBSize ~= 3 then
		return false, "Tune.WeightBSize must have 3 dimensions"
	end
	if tune.FinalDrive <= 0 then
		return false, "Tune.FinalDrive must be > 0"
	end
	if #tune.Ratios < 3 then
		return false, "Tune.Ratios must contain at least Reverse, Neutral, and 1st gear"
	end
	if tune.Redline <= tune.IdleRPM and tune.Engine then
		return false, "Tune.Redline must be greater than Tune.IdleRPM"
	end
	if #tune.TransModes == 0 then
		return false, "Tune.TransModes must contain at least one mode"
	end
	return true, nil
end

function Tunes.register(tuneId: string, tune: VehicleTune)
	assert(tuneId ~= "", "tuneId must be non-empty")
	local ok, reason = Tunes.validate(tune)
	if not ok then
		error(string.format("[OpenChassis] Invalid tune '%s': %s", tuneId, tostring(reason)))
	end
	registry[tuneId] = table.freeze(tune)
end

function Tunes.get(tuneId: string): VehicleTune?
	return registry[tuneId]
end

function Tunes.list(): { string }
	local ids: { string } = {}
	for tuneId in registry do
		table.insert(ids, tuneId)
	end
	table.sort(ids)
	return ids
end

return table.freeze(Tunes)
