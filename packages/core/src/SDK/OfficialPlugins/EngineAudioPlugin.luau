--!strict

local Types = require("../../Shared/Types")

type PluginContext = Types.PluginContext
type PhysicsModifiers = Types.PhysicsModifiers
type TelemetrySnapshot = Types.TelemetrySnapshot
type VehiclePlugin = Types.VehiclePlugin

local DEFAULT_ENGINE_ASSET = "rbxassetid://9112854440"

local EngineAudioPlugin: VehiclePlugin = {
	id = "openchassis.engine-audio",
	minCoreVersion = "0.7.0",
	mount = function(ctx: PluginContext)
		local player = ctx.audio.createPlayer("Engine", DEFAULT_ENGINE_ASSET, true)
		player.PlaybackSpeed = 0.65
		player.Volume = 0.25
		player:Play()

		ctx.hooks.onPhysicsStep(
			function(telemetry: TelemetrySnapshot, _dt: number, _out: PhysicsModifiers)
				local rpmNorm = math.clamp(telemetry.engineRpm / 7500, 0, 1.1)
				player.PlaybackSpeed = 0.55 + rpmNorm * 1.45
				player.Volume = 0.18 + math.clamp(telemetry.throttle, 0, 1) * 0.42 + rpmNorm * 0.15
			end
		)
	end,
}

return table.freeze(EngineAudioPlugin)
