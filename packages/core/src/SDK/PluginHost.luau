--!strict

local Types = require("../Shared/Types")

local PluginRegistry = require("./PluginRegistry")

type AudioChannel = Types.AudioChannel
type PhysicsHookFn = Types.PhysicsHookFn
type PhysicsModifiers = Types.PhysicsModifiers
type PluginContext = Types.PluginContext
type TelemetrySnapshot = Types.TelemetrySnapshot

export type InputRigLike = {
	addAction: (
		name: string,
		actionType: Enum.InputActionType,
		keyCode: Enum.KeyCode?
	) -> InputAction,
	rebind: (actionName: string, keyCode: Enum.KeyCode) -> boolean,
	getAction: (name: string) -> InputAction?,
}

export type AudioRigLike = {
	createPlayer: (channel: AudioChannel, assetId: string, looping: boolean?) -> AudioPlayer,
	setChannelVolume: (channel: AudioChannel, volume: number) -> (),
}

export type PluginHostConfig = {
	vehicleId: string,
	tuneId: string,
	model: Model,
	telemetry: TelemetrySnapshot,
	inputRig: InputRigLike,
	audioRig: AudioRigLike,
	maxExtraForceN: number?,
}

export type PluginHostHandle = {
	evaluateModifiers: (
		telemetry: TelemetrySnapshot,
		dt: number,
		outModifiers: PhysicsModifiers
	) -> (),
	getHookCount: () -> number,
	destroy: () -> (),
}

local DEFAULT_MAX_EXTRA_FORCE_N = 12000

local PluginHost = {}

local function copyTelemetry(src: TelemetrySnapshot, dst: TelemetrySnapshot)
	dst.speedMs = src.speedMs
	dst.engineRpm = src.engineRpm
	dst.gear = src.gear
	dst.throttle = src.throttle
	dst.brake = src.brake
	dst.steerAngleRad = src.steerAngleRad
	dst.absActive = src.absActive
	dst.tcsActive = src.tcsActive
	dst.escActive = src.escActive
end

function PluginHost.create(config: PluginHostConfig): PluginHostHandle
	local maxExtraForceN = config.maxExtraForceN or DEFAULT_MAX_EXTRA_FORCE_N
	local hooks: { PhysicsHookFn } = {}
	local cleanups: { Types.PluginCleanup } = {}
	local busFolder = Instance.new("Folder")
	busFolder.Name = "OpenChassisPluginBus"
	local busEvents: { [string]: BindableEvent } = {}

	local liveTelemetry: TelemetrySnapshot = {
		speedMs = config.telemetry.speedMs,
		engineRpm = config.telemetry.engineRpm,
		gear = config.telemetry.gear,
		throttle = config.telemetry.throttle,
		brake = config.telemetry.brake,
		steerAngleRad = config.telemetry.steerAngleRad,
		absActive = config.telemetry.absActive,
		tcsActive = config.telemetry.tcsActive,
		escActive = config.telemetry.escActive,
	}

	local function getChannelEvent(channel: string): BindableEvent
		local existing: BindableEvent? = busEvents[channel]
		if existing ~= nil then
			return existing
		end
		local ev = Instance.new("BindableEvent")
		ev.Name = channel
		ev.Parent = busFolder
		busEvents[channel] = ev
		return ev
	end

	for _, plugin in PluginRegistry.getAll() do
		local cleanup = PluginRegistry.createCleanup()
		table.insert(cleanups, cleanup)

		local ctx: PluginContext = {
			vehicleId = config.vehicleId,
			tuneId = config.tuneId,
			model = config.model,
			telemetry = liveTelemetry,
			input = {
				addAction = function(
					name: string,
					actionType: Enum.InputActionType,
					keyCode: Enum.KeyCode?
				): InputAction
					return config.inputRig.addAction(name, actionType, keyCode)
				end,
				rebind = function(actionName: string, keyCode: Enum.KeyCode): boolean
					return config.inputRig.rebind(actionName, keyCode)
				end,
				getState = function(actionName: string): any
					local action = config.inputRig.getAction(actionName)
					return if action ~= nil then action:GetState() else nil
				end,
			},
			audio = {
				createPlayer = function(
					channel: AudioChannel,
					assetId: string,
					looping: boolean?
				): AudioPlayer
					local player = config.audioRig.createPlayer(channel, assetId, looping)
					cleanup:add(function()
						player:Stop()
						player:Destroy()
					end)
					return player
				end,
				setChannelVolume = function(channel: AudioChannel, volume: number)
					config.audioRig.setChannelVolume(channel, volume)
				end,
			},
			network = {
				send = function(channel: string, payload: unknown)
					getChannelEvent(channel):Fire(payload)
				end,
				onReceive = function(
					channel: string,
					handler: (payload: unknown) -> ()
				): RBXScriptConnection
					local conn = getChannelEvent(channel).Event:Connect(handler)
					cleanup:add(conn)
					return conn
				end,
			},
			hooks = {
				onPhysicsStep = function(fn: PhysicsHookFn): () -> ()
					table.insert(hooks, fn)
					local disconnected = false
					local function removeFn()
						if disconnected then
							return
						end
						disconnected = true
						local idx = table.find(hooks, fn)
						if idx ~= nil then
							table.remove(hooks, idx)
						end
					end
					cleanup:add(removeFn)
					return removeFn
				end,
			},
			cleanup = cleanup,
		}

		local ok, err = (pcall :: any)(plugin.mount, ctx)
		if not ok then
			warn(
				string.format(
					"[OpenChassis.SDK] Plugin '%s' mount failed: %s",
					plugin.id,
					tostring(err)
				)
			)
		end
	end

	local destroyed = false
	return {
		evaluateModifiers = function(
			telemetry: TelemetrySnapshot,
			dt: number,
			outModifiers: PhysicsModifiers
		)
			copyTelemetry(telemetry, liveTelemetry)
			PluginRegistry.resetModifiers(outModifiers)
			if destroyed then
				return
			end
			for _, hookFn in hooks do
				local ok, err = (pcall :: any)(hookFn, liveTelemetry, dt, outModifiers)
				if not ok then
					warn(string.format("[OpenChassis.SDK] Physics hook error: %s", tostring(err)))
				end
			end
			PluginRegistry.clampModifiers(outModifiers, maxExtraForceN)
		end,
		getHookCount = function(): number
			return #hooks
		end,
		destroy = function()
			if destroyed then
				return
			end
			destroyed = true
			for i = #cleanups, 1, -1 do
				cleanups[i]:clean()
			end
			table.clear(cleanups)
			table.clear(hooks)
			table.clear(busEvents)
			busFolder:Destroy()
		end,
	}
end

return table.freeze(PluginHost)
