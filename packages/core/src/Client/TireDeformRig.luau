--!strict

-- Client-only visual adapter driving optional SkinnedMesh wheel Bones from
-- physical tire deformation parameters (04-tires/08 §8.5).
-- Performs zero simulation writes and gracefully no-ops on rigid wheels.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TireDeformation = require(ReplicatedStorage.OpenChassis.Physics.TireDeformation)
local Units = require(ReplicatedStorage.OpenChassis.Physics.Units)

local VehicleRig = require("../Shared/VehicleRig")

type ResolvedRig = VehicleRig.ResolvedRig
type DeformationOutput = TireDeformation.DeformationOutput

export type BoneRole =
	"ContactFlatten"
	| "SidewallBulge"
	| "LateralFlex"
	| "TreadWindup"
	| "TreadRing"

export type VisualLimits = {
	maxFlattenMeters: number,
	maxBulgeMeters: number,
	maxLateralMeters: number,
	maxWindupRad: number,
}

export type DeformDriver = {
	contactFlatten: number,
	sidewallBulge: number,
	lateralFlex: number,
	longitudinalWindup: number,
	flatRatio: number,
}

export type WheelBoneEntry = {
	bone: Bone,
	role: BoneRole,
	lateralSign: number,
	ringAngleRad: number,
}

export type SkinnedWheelRig = {
	wheel: BasePart,
	name: string,
	isLeft: boolean,
	bones: { WheelBoneEntry },
}

export type RigHandle = {
	hasBones: boolean,
	wheels: { SkinnedWheelRig },
	wheelsByName: { [string]: SkinnedWheelRig },
	limits: VisualLimits,
}

local DEFAULT_LIMITS: VisualLimits = table.freeze({
	maxFlattenMeters = 0.045,
	maxBulgeMeters = 0.025,
	maxLateralMeters = 0.035,
	maxWindupRad = 0.12,
})

local ATTRIBUTES = table.freeze({
	ContactFlatten = "TireContactFlatten",
	SidewallBulge = "TireSidewallBulge",
	LateralFlex = "TireLateralFlex",
	LongitudinalWindup = "TireLongitudinalWindup",
	FlatRatio = "TireFlatRatio",
	BoneRole = "TireDeformRole",
})

local function sanitize(value: number, fallback: number): number
	if value ~= value or value == math.huge or value == -math.huge then
		return fallback
	end
	return value
end

local function readAttr(inst: Instance, attrName: string): number
	local raw = inst:GetAttribute(attrName)
	return if typeof(raw) == "number" then sanitize(raw, 0) else 0
end

local function hasToken(text: string, a: string, b: string?, c: string?, d: string?): boolean
	return string.find(text, a, 1, true) ~= nil
		or (b ~= nil and string.find(text, b, 1, true) ~= nil)
		or (c ~= nil and string.find(text, c, 1, true) ~= nil)
		or (d ~= nil and string.find(text, d, 1, true) ~= nil)
end

local function classifyBone(bone: Bone): BoneRole?
	local raw = bone:GetAttribute(ATTRIBUTES.BoneRole)
	if
		raw == "ContactFlatten"
		or raw == "SidewallBulge"
		or raw == "LateralFlex"
		or raw == "TreadWindup"
		or raw == "TreadRing"
	then
		return raw :: BoneRole
	end
	local name = string.lower(bone.Name)
	if hasToken(name, "ring", "sector") then
		return "TreadRing"
	elseif hasToken(name, "flatten", "contact", "squash", "bottom") then
		return "ContactFlatten"
	elseif hasToken(name, "bulge", "sidewall") then
		return "SidewallBulge"
	elseif hasToken(name, "lateral", "shear", "flex") then
		return "LateralFlex"
	elseif hasToken(name, "windup", "twist") then
		return "TreadWindup"
	end
	return nil
end

local function resolveLateralSign(bone: Bone): number
	if math.abs(bone.Position.X) > 1e-4 then
		return if bone.Position.X >= 0 then 1 else -1
	end
	return if hasToken(string.lower(bone.Name), "left", "inner") then -1 else 1
end

local function collectWheelBones(wheel: BasePart): { WheelBoneEntry }
	local entries: { WheelBoneEntry } = {}
	for _, desc in wheel:GetDescendants() do
		if not desc:IsA("Bone") then
			continue
		end
		local role = classifyBone(desc)
		if role == nil then
			continue
		end
		local pos = desc.Position
		table.insert(entries, {
			bone = desc,
			role = role :: BoneRole,
			lateralSign = resolveLateralSign(desc),
			ringAngleRad = math.atan2(pos.Z, -pos.Y),
		})
	end
	return entries
end

local attrScratch: DeformDriver = {
	contactFlatten = 0,
	sidewallBulge = 0,
	lateralFlex = 0,
	longitudinalWindup = 0,
	flatRatio = 0,
}

local function applyDriver(
	wheelRig: SkinnedWheelRig,
	limits: VisualLimits,
	driver: DeformDriver | DeformationOutput,
	spinAngleRad: number
)
	local flatten = math.clamp(sanitize(driver.contactFlatten, 0), 0, 1)
	local bulge = math.clamp(sanitize(driver.sidewallBulge, 0), 0, 1)
	local lat = math.clamp(sanitize(driver.lateralFlex, 0), -1, 1)
	local windup = math.clamp(sanitize(driver.longitudinalWindup, 0), -1, 1)
	local flat = math.clamp(sanitize(driver.flatRatio, 0), 0, 1)
	local safeSpin = sanitize(spinAngleRad, 0)

	local flatS = Units.metersToStuds(flatten * math.max(limits.maxFlattenMeters, 0))
	local bulgeS =
		Units.metersToStuds(math.min(1, bulge + 0.15 * flat) * math.max(limits.maxBulgeMeters, 0))
	local latS = Units.metersToStuds(lat * math.max(limits.maxLateralMeters, 0))
	local windA = windup * math.max(limits.maxWindupRad, 0)

	for _, entry in wheelRig.bones do
		local role = entry.role
		if role == "ContactFlatten" then
			entry.bone.Transform = CFrame.new(latS * 0.5, flatS, 0)
		elseif role == "SidewallBulge" then
			entry.bone.Transform =
				CFrame.new(entry.lateralSign * bulgeS + latS * 0.35, -flatS * 0.25, 0)
		elseif role == "LateralFlex" then
			entry.bone.Transform = CFrame.new(latS, 0, 0)
		elseif role == "TreadWindup" then
			entry.bone.Transform = CFrame.Angles(windA, 0, 0)
		else
			-- TreadRing: deform only bones passing through the bottom contact patch.
			local w = math.max(0, math.cos(entry.ringAngleRad + safeSpin))
			local w2 = w * w
			if w2 > 1e-4 then
				local radIn = flatS * w2
				local dx = (entry.lateralSign * bulgeS + latS) * w2
				local dy = radIn * math.cos(entry.ringAngleRad)
				local dz = -radIn * math.sin(entry.ringAngleRad)
				entry.bone.Transform = CFrame.new(dx, dy, dz) * CFrame.Angles(windA * w2, 0, 0)
			else
				entry.bone.Transform = CFrame.identity
			end
		end
	end
end

local TireDeformRig = {}
TireDeformRig.DEFAULT_LIMITS = DEFAULT_LIMITS
TireDeformRig.ATTRIBUTES = ATTRIBUTES

function TireDeformRig.buildFromWheels(wheels: { BasePart }, limits: VisualLimits?): RigHandle
	local skinned: { SkinnedWheelRig } = {}
	local byName: { [string]: SkinnedWheelRig } = {}
	for _, wheel in wheels do
		local bones = collectWheelBones(wheel)
		if #bones == 0 then
			continue
		end
		local entry: SkinnedWheelRig = {
			wheel = wheel,
			name = wheel.Name,
			isLeft = wheel.Name == "FL" or wheel.Name == "RL",
			bones = bones,
		}
		table.insert(skinned, entry)
		byName[wheel.Name] = entry
	end
	return {
		hasBones = #skinned > 0,
		wheels = skinned,
		wheelsByName = byName,
		limits = limits or DEFAULT_LIMITS,
	}
end

function TireDeformRig.build(rig: ResolvedRig, limits: VisualLimits?): RigHandle
	return TireDeformRig.buildFromWheels(rig.wheels, limits)
end

function TireDeformRig.applyWheel(
	wheelRig: SkinnedWheelRig,
	driver: DeformDriver | DeformationOutput,
	limits: VisualLimits?,
	spinAngleRad: number?
)
	if #wheelRig.bones == 0 then
		return
	end
	applyDriver(wheelRig, limits or DEFAULT_LIMITS, driver, spinAngleRad or 0)
end

function TireDeformRig.update(
	handle: RigHandle,
	driversByName: { [string]: DeformDriver | DeformationOutput },
	spinByName: { [string]: number }?
)
	if not handle.hasBones then
		return
	end
	for _, wheelRig in handle.wheels do
		local driver = driversByName[wheelRig.name]
		if driver ~= nil then
			local spin = if spinByName ~= nil then spinByName[wheelRig.name] or 0 else 0
			applyDriver(wheelRig, handle.limits, driver, spin)
		end
	end
end

function TireDeformRig.updateFromAttributes(handle: RigHandle, spinByName: { [string]: number }?)
	if not handle.hasBones then
		return
	end
	for _, wheelRig in handle.wheels do
		local w = wheelRig.wheel
		attrScratch.contactFlatten = readAttr(w, ATTRIBUTES.ContactFlatten)
		attrScratch.sidewallBulge = readAttr(w, ATTRIBUTES.SidewallBulge)
		attrScratch.lateralFlex = readAttr(w, ATTRIBUTES.LateralFlex)
		attrScratch.longitudinalWindup = readAttr(w, ATTRIBUTES.LongitudinalWindup)
		attrScratch.flatRatio = readAttr(w, ATTRIBUTES.FlatRatio)
		local spin = if spinByName ~= nil then spinByName[wheelRig.name] or 0 else 0
		applyDriver(wheelRig, handle.limits, attrScratch, spin)
	end
end

function TireDeformRig.reset(handle: RigHandle)
	if not handle.hasBones then
		return
	end
	for _, wheelRig in handle.wheels do
		for _, entry in wheelRig.bones do
			entry.bone.Transform = CFrame.identity
		end
	end
end

return table.freeze(TireDeformRig)
