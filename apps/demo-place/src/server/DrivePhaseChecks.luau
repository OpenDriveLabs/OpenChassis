--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local OpenChassisCore = require(ReplicatedStorage.OpenChassis.Core)
local Physics = require(ReplicatedStorage.OpenChassis.Physics)

export type ScenarioResult = {
	name: string,
	passed: boolean,
	details: string,
	metrics: { [string]: any }?,
}

local function fail(name: string, details: string): ScenarioResult
	return { name = name, passed = false, details = details }
end

local function pass(name: string, details: string): ScenarioResult
	return { name = name, passed = true, details = details }
end

local function runPhase4SimcadeCheck(): ScenarioResult
	local defaultTune = OpenChassisCore.Tunes.get("Default")
	if defaultTune == nil then
		return fail("Phase4SimcadeCheck", "Missing Default tune")
	end

	local sim = defaultTune.Simcade
	if
		sim.pacejkaTire.pacejkaD <= 0
		or sim.pacejkaTire.wheelInertiaKgm2 <= 0
		or sim.arbCamber.frontArbStiffnessNm <= 0
		or sim.forcedInduction.maxBoostBar <= 0
	then
		return fail("Phase4SimcadeCheck", "Invalid Simcade tune fields")
	end

	local dryGrip = Physics.SurfaceMap.resolve("Asphalt", 0, sim.tireCompound)
	local iceGrip = Physics.SurfaceMap.resolve("Ice", 0.5, sim.tireCompound)
	if dryGrip.gripScale <= iceGrip.gripScale then
		return fail("Phase4SimcadeCheck", "SurfaceMap Dry Asphalt must exceed Ice grip")
	end

	local clientFolder = ReplicatedStorage.OpenChassis.Core:FindFirstChild("Client")
	if clientFolder == nil or clientFolder:FindFirstChild("CornerTractionStep") == nil then
		return fail("Phase4SimcadeCheck", "Missing Core.Client.CornerTractionStep")
	end

	local vehicles = Workspace:FindFirstChild("Vehicles")
	local demoCar = if vehicles ~= nil then vehicles:FindFirstChild("DemoCar") else nil
	local hull = if demoCar ~= nil then demoCar:FindFirstChild("#CollisionHull", true) else nil
	if hull == nil or not hull:IsA("BasePart") or not hull.CanCollide then
		return fail("Phase4SimcadeCheck", "Missing collidable #CollisionHull on DemoCar")
	end

	return pass(
		"Phase4SimcadeCheck",
		string.format(
			"Pacejka/ARB/Turbo/Assists + #CollisionHull active (compound=%s, dry=%.2f, ice=%.2f)",
			sim.tireCompound,
			dryGrip.gripScale,
			iceGrip.gripScale
		)
	)
end

return table.freeze({
	Phase4SimcadeCheck = runPhase4SimcadeCheck,
})
