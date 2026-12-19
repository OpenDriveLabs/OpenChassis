--!strict

local DefaultTune = require("@self/Default")
local NextGenPresets = require("@self/NextGenPresets")
local TuneTypes = require("./TuneTypes")

export type VehicleTune = TuneTypes.VehicleTune
export type NextGenPreset = NextGenPresets.NextGenPreset
export type NextGenPresetId = NextGenPresets.NextGenPresetId

local function patch<T>(base: T, overrides: { [string]: any }): T
	local copy = table.clone(base :: any)
	for key, value in overrides do
		copy[key] = value
	end
	return (table.freeze(copy) :: any) :: T
end

local SedanGTTune: VehicleTune = patch(DefaultTune, {
	Weight = 1520,
	ShapecastSuspension = patch(DefaultTune.ShapecastSuspension, {
		FrontFrequencyHz = 1.75,
		RearFrequencyHz = 1.85,
		FrontDampingBump = 0.58,
		RearDampingBump = 0.58,
	}),
	BasicPowertrain = patch(DefaultTune.BasicPowertrain, {
		peakTorqueNm = 540,
		redlineTorqueNm = 370,
		maxBrakeTorqueNm = 6200,
		driveBias = 0.58,
	}),
	Simcade = patch(DefaultTune.Simcade, {
		tireCompound = "Sport",
	}),
})

local SportsGTTune: VehicleTune = patch(DefaultTune, {
	Weight = 1380,
	Redline = 8200,
	ShiftRPM = 7800,
	ShapecastSuspension = patch(DefaultTune.ShapecastSuspension, {
		FrontFrequencyHz = 2.15,
		RearFrequencyHz = 2.25,
		FrontDampingBump = 0.65,
		FrontDampingRebound = 0.88,
		RearDampingBump = 0.65,
		RearDampingRebound = 0.88,
		FrontRestLengthMeters = 0.36,
		RearRestLengthMeters = 0.36,
	}),
	BasicPowertrain = patch(DefaultTune.BasicPowertrain, {
		peakTorqueNm = 640,
		redlineTorqueNm = 460,
		redlineRpm = 8200,
		shiftUpRpm = 7800,
		maxBrakeTorqueNm = 6400,
		driveBias = 0.65,
	}),
	Simcade = patch(DefaultTune.Simcade, {
		tireCompound = "SemiSlick",
	}),
})

local OffRoad4x4Tune: VehicleTune = patch(DefaultTune, {
	Weight = 2050,
	Redline = 5800,
	ShiftRPM = 5400,
	FinalDrive = 4.10,
	ShapecastSuspension = patch(DefaultTune.ShapecastSuspension, {
		FrontFrequencyHz = 1.25,
		RearFrequencyHz = 1.30,
		FrontDampingBump = 0.48,
		FrontDampingRebound = 0.72,
		RearDampingBump = 0.48,
		RearDampingRebound = 0.72,
		FrontRestLengthMeters = 0.56,
		RearRestLengthMeters = 0.56,
	}),
	BasicPowertrain = patch(DefaultTune.BasicPowertrain, {
		peakTorqueNm = 580,
		peakTorqueRpm = 2400,
		redlineRpm = 5800,
		shiftUpRpm = 5400,
		finalDrive = 4.10,
		maxBrakeTorqueNm = 6200,
		driveBias = 0.50,
	}),
	Simcade = patch(DefaultTune.Simcade, {
		tireCompound = "OffRoad",
	}),
})

local registry: { [string]: VehicleTune } = {
	Default = DefaultTune,
	SedanGT = SedanGTTune,
	SportsGT = SportsGTTune,
	OffRoad4x4 = OffRoad4x4Tune,
}

local Tunes = {}
Tunes.NextGenPresets = NextGenPresets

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
