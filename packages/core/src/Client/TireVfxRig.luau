--!strict

-- Client-only visual/audio adapter driving optional per-wheel ParticleEmitters
-- (TireSmoke, SurfaceSpray, RimSparks), Trail (Skidmark), and AudioPlayer (TireSqueal).
-- Strictly read-only on simulation state; graceful zero-error no-op when nodes are absent.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TireFeedback = require(ReplicatedStorage.OpenChassis.Physics.TireFeedback)

local VehicleRig = require("../Shared/VehicleRig")

export type VfxConfig = {
	maxSmokeRate: number,
	maxSprayRate: number,
	maxSparkRate: number,
	maxSquealVolume: number,
	baseSquealPitch: number,
	audioSmoothRateHz: number,
	referenceTireWidthM: number,
}

export type FeedbackDriver = {
	squealVolume: number,
	squealPitchShift: number,
	smokeRate: number,
	skidmarkOpacity: number,
	skidmarkWidthMeters: number?,
	surfaceSprayIntensity: number,
	rimSparkIntensity: number,
}

export type WheelVfxEntry = {
	source: Instance,
	name: string,
	smoke: ParticleEmitter?,
	spray: ParticleEmitter?,
	sparks: ParticleEmitter?,
	skidmark: Trail?,
	squeal: AudioPlayer?,
	smoothedVolume: number,
	smoothedPitchShift: number,
	lastSkidOpacity: number,
	lastSkidWidthScale: number,
}

export type RigHandle = {
	hasEffects: boolean,
	wheels: { WheelVfxEntry },
	wheelsByName: { [string]: WheelVfxEntry },
	config: VfxConfig,
}

type Driver = FeedbackDriver | TireFeedback.FeedbackOutput
type Entry = WheelVfxEntry

local MIN_ACTIVE, SKID_EPS, WIDTH_EPS = 0.01, 0.02, 0.05

local DEFAULT_CONFIG: VfxConfig = table.freeze({
	maxSmokeRate = 85,
	maxSprayRate = 110,
	maxSparkRate = 95,
	maxSquealVolume = 0.85,
	baseSquealPitch = 1.0,
	audioSmoothRateHz = 15,
	referenceTireWidthM = 0.245,
})

local NODE_NAMES = table.freeze({
	TireSmoke = "TireSmoke",
	SurfaceSpray = "SurfaceSpray",
	RimSparks = "RimSparks",
	Skidmark = "Skidmark",
	TireSqueal = "TireSqueal",
})

local ATTRIBUTES = table.freeze({
	SquealVolume = "TireSquealVolume",
	SquealPitchShift = "TireSquealPitchShift",
	SmokeRate = "TireSmokeRate",
	SkidmarkOpacity = "TireSkidmarkOpacity",
	SkidmarkWidthM = "TireSkidmarkWidthM",
	SurfaceSpray = "TireSurfaceSpray",
	RimSparks = "TireRimSparks",
})

local attrScratch: FeedbackDriver = ({} :: any) :: FeedbackDriver

local function fo(v: number, fb: number): number
	return if v ~= v or v == math.huge or v == -math.huge then fb else v
end

local function clampDt(dt: number?): number
	return math.clamp(fo(dt or (1 / 60), 1 / 60), 0, 0.25)
end

local function readAttr(inst: Instance, attrName: string): number
	local raw = inst:GetAttribute(attrName)
	return if typeof(raw) == "number" then fo(raw, 0) else 0
end

local function assignNode(e: Entry, inst: Instance)
	local n = inst.Name
	if e.smoke == nil and n == NODE_NAMES.TireSmoke and inst:IsA("ParticleEmitter") then
		e.smoke = inst
	elseif e.spray == nil and n == NODE_NAMES.SurfaceSpray and inst:IsA("ParticleEmitter") then
		e.spray = inst
	elseif e.sparks == nil and n == NODE_NAMES.RimSparks and inst:IsA("ParticleEmitter") then
		e.sparks = inst
	elseif e.skidmark == nil and n == NODE_NAMES.Skidmark and inst:IsA("Trail") then
		e.skidmark = inst
	elseif e.squeal == nil and n == NODE_NAMES.TireSqueal and inst:IsA("AudioPlayer") then
		e.squeal = inst
	end
end

local function collectNodes(root: Instance, wheelName: string): Entry?
	local e: Entry = {
		source = root,
		name = wheelName,
		smoothedVolume = 0,
		smoothedPitchShift = 0,
		lastSkidOpacity = -1,
		lastSkidWidthScale = -1,
	}
	-- Prefer children under wheel Attachments, then fall back to remaining descendants.
	local descs = root:GetDescendants()
	for _, d in descs do
		if d:IsA("Attachment") then
			for _, c in d:GetChildren() do
				assignNode(e, c)
			end
		end
	end
	for _, d in descs do
		assignNode(e, d)
	end
	local anyNode = (e.smoke or e.spray or e.sparks or e.skidmark or e.squeal) ~= nil
	return if anyNode then e else nil
end

local function driveEmitter(em: ParticleEmitter?, val: number, maxRate: number)
	if em ~= nil then
		local c = math.clamp(val, 0, 1)
		em.Rate, em.Enabled = if c > MIN_ACTIVE then c * math.max(maxRate, 0) else 0, c > MIN_ACTIVE
	end
end

local function driveSkidmark(e: Entry, opacity: number, widthM: number, cfg: VfxConfig)
	local trail = e.skidmark
	if trail ~= nil then
		local c = math.clamp(opacity, 0, 1)
		if c <= MIN_ACTIVE then
			trail.Enabled = false
			return
		end
		if math.abs(c - e.lastSkidOpacity) >= SKID_EPS then
			trail.Transparency, e.lastSkidOpacity = NumberSequence.new(1 - c), c
		end
		if widthM > 0 then
			local sc = math.clamp(widthM / math.max(cfg.referenceTireWidthM, 0.05), 0.25, 3.0)
			if math.abs(sc - e.lastSkidWidthScale) >= WIDTH_EPS then
				trail.WidthScale, e.lastSkidWidthScale = NumberSequence.new(sc), sc
			end
		end
		trail.Enabled = true
	end
end

local function driveSqueal(e: Entry, tVol: number, tPitch: number, cfg: VfxConfig, dt: number)
	local p = e.squeal
	if p ~= nil then
		local hz = math.max(fo(cfg.audioSmoothRateHz, 15), 0.1)
		local a = if dt > 0 then 1 - math.exp(-hz * dt) else 1
		local sv, sp = e.smoothedVolume, e.smoothedPitchShift
		local vol = sv + (math.clamp(tVol, 0, 1) - sv) * a
		local pitch = sp + (math.clamp(tPitch, -0.5, 1) - sp) * a
		e.smoothedVolume, e.smoothedPitchShift = vol, pitch
		if vol > MIN_ACTIVE * 0.5 then
			p.Looping, p.Volume = true, vol * math.max(cfg.maxSquealVolume, 0)
			p.PlaybackSpeed = math.max(0.1, cfg.baseSquealPitch * (1 + pitch))
			if not p.IsPlaying then
				p:Play()
			end
		else
			e.smoothedVolume, p.Volume = 0, 0
			if p.IsPlaying then
				p:Stop()
			end
		end
	end
end

local function applyEntry(e: Entry, drv: Driver, cfg: VfxConfig, dt: number)
	driveEmitter(e.smoke, fo(drv.smokeRate, 0), cfg.maxSmokeRate)
	driveEmitter(e.spray, fo(drv.surfaceSprayIntensity, 0), cfg.maxSprayRate)
	driveEmitter(e.sparks, fo(drv.rimSparkIntensity, 0), cfg.maxSparkRate)
	driveSkidmark(e, fo(drv.skidmarkOpacity, 0), fo(drv.skidmarkWidthMeters or 0, 0), cfg)
	driveSqueal(e, fo(drv.squealVolume, 0), fo(drv.squealPitchShift, 0), cfg, dt)
end

local function newHandle(cfg: VfxConfig?): RigHandle
	return { hasEffects = false, wheels = {}, wheelsByName = {}, config = cfg or DEFAULT_CONFIG }
end

local function pushWheel(handle: RigHandle, root: Instance, name: string)
	local entry = collectNodes(root, name)
	if entry ~= nil then
		table.insert(handle.wheels, entry)
		handle.wheelsByName[name] = entry
		handle.hasEffects = true
	end
end

local TireVfxRig = {}
TireVfxRig.DEFAULT_CONFIG = DEFAULT_CONFIG
TireVfxRig.NODE_NAMES = NODE_NAMES
TireVfxRig.ATTRIBUTES = ATTRIBUTES

function TireVfxRig.buildFromAttachments(map: { [string]: Instance }, cfg: VfxConfig?): RigHandle
	local handle = newHandle(cfg)
	for wheelName, root in map do
		pushWheel(handle, root, wheelName)
	end
	return handle
end

function TireVfxRig.buildFromWheels(wheels: { BasePart }, cfg: VfxConfig?): RigHandle
	local handle = newHandle(cfg)
	for _, wheel in wheels do
		pushWheel(handle, wheel, wheel.Name)
	end
	return handle
end

function TireVfxRig.build(rig: VehicleRig.ResolvedRig, cfg: VfxConfig?): RigHandle
	local handle = TireVfxRig.buildFromWheels(rig.wheels, cfg)
	for _, wheel in rig.wheels do
		if handle.wheelsByName[wheel.Name] == nil then
			local att = rig.body:FindFirstChild("Wheel_" .. wheel.Name, true)
				or rig.body:FindFirstChild("#OC_TireAtt_" .. wheel.Name, true)
			if att ~= nil then
				pushWheel(handle, att, wheel.Name)
			end
		end
	end
	return handle
end

function TireVfxRig.applyWheel(entry: Entry, driver: Driver, cfg: VfxConfig?, dt: number?)
	applyEntry(entry, driver, cfg or DEFAULT_CONFIG, clampDt(dt))
end

function TireVfxRig.update(handle: RigHandle, driversByName: { [string]: Driver }, dt: number?)
	if handle.hasEffects then
		local safeDt = clampDt(dt)
		for _, entry in handle.wheels do
			local drv = driversByName[entry.name]
			if drv ~= nil then
				applyEntry(entry, drv, handle.config, safeDt)
			end
		end
	end
end

function TireVfxRig.updateFromAttributes(handle: RigHandle, dt: number?)
	if handle.hasEffects then
		local safeDt, A, d, r = clampDt(dt), ATTRIBUTES, attrScratch, readAttr
		for _, entry in handle.wheels do
			local s = entry.source
			d.squealVolume, d.squealPitchShift = r(s, A.SquealVolume), r(s, A.SquealPitchShift)
			d.smokeRate, d.skidmarkOpacity = r(s, A.SmokeRate), r(s, A.SkidmarkOpacity)
			d.skidmarkWidthMeters = r(s, A.SkidmarkWidthM)
			d.surfaceSprayIntensity, d.rimSparkIntensity = r(s, A.SurfaceSpray), r(s, A.RimSparks)
			applyEntry(entry, d, handle.config, safeDt)
		end
	end
end

function TireVfxRig.reset(handle: RigHandle)
	if handle.hasEffects then
		local d = attrScratch
		d.squealVolume, d.squealPitchShift, d.smokeRate, d.skidmarkOpacity = 0, 0, 0, 0
		d.skidmarkWidthMeters, d.surfaceSprayIntensity, d.rimSparkIntensity = 0, 0, 0
		for _, entry in handle.wheels do
			applyEntry(entry, d, handle.config, 0)
			entry.lastSkidOpacity, entry.lastSkidWidthScale = -1, -1
		end
	end
end

return table.freeze(TireVfxRig)
