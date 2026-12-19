--!strict

-- Strictly read-only client RenderStepped visual/audio bridge for NextGenCornerStep.
-- Lazily binds TireDeformRig and TireVfxRig once per session, forwards live deformation
-- and feedback outputs with O(1) no-op on rigid wheels without bones/VFX, and publishes
-- throttled wheel-attachment telemetry attributes with zero hot-path allocations.

local NextGenCornerStep = require("./NextGenCornerStep")
local SuspensionRuntime = require("../Shared/SuspensionRuntime")
local TireDeformRig = require("./TireDeformRig")
local TireVfxRig = require("./TireVfxRig")
local VehicleRig = require("../Shared/VehicleRig")

type ResolvedRig = VehicleRig.ResolvedRig
type SuspensionState = SuspensionRuntime.SuspensionState
type NextGenState = NextGenCornerStep.NextGenState
type DeformLimits = TireDeformRig.VisualLimits
type VfxConfig = TireVfxRig.VfxConfig

export type BridgeConfig = {
	attributeHz: number?,
	deformLimits: DeformLimits?,
	vfxConfig: VfxConfig?,
	publishAttributes: boolean?,
}

export type BridgeHandle = {
	isBound: () -> boolean,
	hasBones: () -> boolean,
	hasEffects: () -> boolean,
	update: (ngState: NextGenState, susState: SuspensionState, dtRender: number?) -> (),
	reset: (susState: SuspensionState?) -> (),
	destroy: (susState: SuspensionState?) -> (),
}

type AttrCache = {
	tireTempC: number,
	tirePressureKpa: number,
	tireWear: number,
	brakeTempC: number,
	deformFlatten: number,
	deformBulge: number,
}

local DEFAULT_ATTR_HZ = 20
local TEMP_EPS = 0.1
local PRESS_EPS = 0.1
local RATIO_EPS = 0.002

local TELEMETRY_ATTRIBUTES = table.freeze({
	TireTempC = "TireTempC",
	TirePressureKpa = "TirePressureKpa",
	TireWear = "TireWear",
	BrakeTempC = "BrakeTempC",
	DeformFlatten = "DeformFlatten",
	DeformBulge = "DeformBulge",
})

local function finiteOr(value: number, fallback: number): number
	if value ~= value or value == math.huge or value == -math.huge then
		return fallback
	end
	return value
end

local function round1(value: number): number
	return math.round(value * 10) * 0.1
end

local function round3(value: number): number
	return math.round(value * 1000) * 0.001
end

local function writeIfChanged(
	inst: Instance,
	attrName: string,
	newVal: number,
	oldVal: number,
	eps: number
): number
	if math.abs(newVal - oldVal) >= eps then
		inst:SetAttribute(attrName, newVal)
		return newVal
	end
	return oldVal
end

local function clearCornerAttributes(att: Attachment)
	att:SetAttribute(TELEMETRY_ATTRIBUTES.TireTempC, nil)
	att:SetAttribute(TELEMETRY_ATTRIBUTES.TirePressureKpa, nil)
	att:SetAttribute(TELEMETRY_ATTRIBUTES.TireWear, nil)
	att:SetAttribute(TELEMETRY_ATTRIBUTES.BrakeTempC, nil)
	att:SetAttribute(TELEMETRY_ATTRIBUTES.DeformFlatten, nil)
	att:SetAttribute(TELEMETRY_ATTRIBUTES.DeformBulge, nil)
end

local function makeAttrCache(): AttrCache
	return {
		tireTempC = -math.huge,
		tirePressureKpa = -math.huge,
		tireWear = -math.huge,
		brakeTempC = -math.huge,
		deformFlatten = -math.huge,
		deformBulge = -math.huge,
	}
end

local function resetCache(cache: AttrCache)
	cache.tireTempC = -math.huge
	cache.tirePressureKpa = -math.huge
	cache.tireWear = -math.huge
	cache.brakeTempC = -math.huge
	cache.deformFlatten = -math.huge
	cache.deformBulge = -math.huge
end

local NextGenVisualBridge = {}
NextGenVisualBridge.ATTRIBUTES = TELEMETRY_ATTRIBUTES

function NextGenVisualBridge.create(rig: ResolvedRig, config: BridgeConfig?): BridgeHandle
	local cfg = config
	local publishAttrs = if cfg ~= nil and cfg.publishAttributes ~= nil
		then cfg.publishAttributes
		else true
	local attrHz = if cfg ~= nil and cfg.attributeHz ~= nil
		then math.clamp(finiteOr(cfg.attributeHz, DEFAULT_ATTR_HZ), 1, 60)
		else DEFAULT_ATTR_HZ
	local attrInterval = 1 / attrHz
	local deformLimits = if cfg ~= nil then cfg.deformLimits else nil
	local vfxConfig = if cfg ~= nil then cfg.vfxConfig else nil

	local bound = false
	local destroyed = false
	local deformHandle: TireDeformRig.RigHandle? = nil
	local vfxHandle: TireVfxRig.RigHandle? = nil
	local attrAccum = attrInterval
	local spinScratch: { [string]: number } = {}
	local attrCaches: { AttrCache } = {}

	local function ensureBound(cornerCount: number)
		if bound then
			return
		end
		bound = true
		deformHandle = TireDeformRig.build(rig, deformLimits)
		vfxHandle = TireVfxRig.build(rig, vfxConfig)
		for i = 1, cornerCount do
			attrCaches[i] = makeAttrCache()
		end
	end

	local function publishCornerTelemetry(ngState: NextGenState, susState: SuspensionState)
		local A = TELEMETRY_ATTRIBUTES
		for i, corner in susState.corners do
			local ng = ngState.corners[i]
			if ng == nil then
				continue
			end
			local cache = attrCaches[i]
			if cache == nil then
				continue
			end
			local att = corner.tireAttachment
			local tC = round1(finiteOr(ng.thermalOut.treadTempC, 20))
			local pKpa = round1(finiteOr(ng.thermalOut.hotPressurePa, 0) * 0.001)
			local wear = round3(math.clamp(finiteOr(ng.thermalOut.wear, 0), 0, 1))
			local bC = round1(finiteOr(ng.rotorOut.temperatureC, 20))
			local flat = round3(math.clamp(finiteOr(ng.deformOut.contactFlatten, 0), 0, 1))
			local bulge = round3(math.clamp(finiteOr(ng.deformOut.sidewallBulge, 0), 0, 1))

			cache.tireTempC = writeIfChanged(att, A.TireTempC, tC, cache.tireTempC, TEMP_EPS)
			cache.tirePressureKpa =
				writeIfChanged(att, A.TirePressureKpa, pKpa, cache.tirePressureKpa, PRESS_EPS)
			cache.tireWear = writeIfChanged(att, A.TireWear, wear, cache.tireWear, RATIO_EPS)
			cache.brakeTempC = writeIfChanged(att, A.BrakeTempC, bC, cache.brakeTempC, TEMP_EPS)
			cache.deformFlatten =
				writeIfChanged(att, A.DeformFlatten, flat, cache.deformFlatten, RATIO_EPS)
			cache.deformBulge =
				writeIfChanged(att, A.DeformBulge, bulge, cache.deformBulge, RATIO_EPS)
		end
	end

	return {
		isBound = function(): boolean
			return bound
		end,
		hasBones = function(): boolean
			return deformHandle ~= nil and deformHandle.hasBones
		end,
		hasEffects = function(): boolean
			return vfxHandle ~= nil and vfxHandle.hasEffects
		end,
		update = function(ngState: NextGenState, susState: SuspensionState, dtRender: number?)
			if destroyed then
				return
			end
			if not bound then
				ensureBound(#susState.corners)
			end
			local safeDt = math.clamp(finiteOr(dtRender or (1 / 60), 1 / 60), 0, 0.25)

			-- O(1) no-op on rigid wheels without bones.
			if deformHandle ~= nil and deformHandle.hasBones then
				for _, corner in susState.corners do
					spinScratch[corner.name] = corner.spinAngleRad
				end
				TireDeformRig.update(deformHandle, ngState.deformByName, spinScratch)
			end

			-- O(1) no-op on wheels without VFX/audio nodes.
			if vfxHandle ~= nil and vfxHandle.hasEffects then
				TireVfxRig.update(vfxHandle, ngState.feedbackByName, safeDt)
			end

			if publishAttrs then
				attrAccum += safeDt
				if attrAccum >= attrInterval then
					attrAccum %= attrInterval
					publishCornerTelemetry(ngState, susState)
				end
			end
		end,
		reset = function(susState: SuspensionState?)
			if deformHandle ~= nil then
				TireDeformRig.reset(deformHandle)
			end
			if vfxHandle ~= nil then
				TireVfxRig.reset(vfxHandle)
			end
			attrAccum = attrInterval
			for _, cache in attrCaches do
				resetCache(cache)
			end
			if publishAttrs and susState ~= nil then
				for _, corner in susState.corners do
					clearCornerAttributes(corner.tireAttachment)
				end
			end
		end,
		destroy = function(susState: SuspensionState?)
			if destroyed then
				return
			end
			destroyed = true
			if deformHandle ~= nil then
				TireDeformRig.reset(deformHandle)
				deformHandle = nil
			end
			if vfxHandle ~= nil then
				TireVfxRig.reset(vfxHandle)
				vfxHandle = nil
			end
			if publishAttrs and susState ~= nil then
				for _, corner in susState.corners do
					clearCornerAttributes(corner.tireAttachment)
				end
			end
			table.clear(spinScratch)
			table.clear(attrCaches)
		end,
	}
end

return table.freeze(NextGenVisualBridge)
