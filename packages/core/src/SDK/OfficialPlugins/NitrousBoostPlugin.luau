--!strict

local Types = require("../../Shared/Types")

type PluginContext = Types.PluginContext
type PhysicsModifiers = Types.PhysicsModifiers
type TelemetrySnapshot = Types.TelemetrySnapshot
type VehiclePlugin = Types.VehiclePlugin

local NitrousBoostPlugin: VehiclePlugin = {
	id = "openchassis.nitrous-boost",
	minCoreVersion = "0.7.0",
	mount = function(ctx: PluginContext)
		local action =
			ctx.input.addAction("NitrousBoost", Enum.InputActionType.Bool, Enum.KeyCode.LeftAlt)
		local reserve = 1.0

		ctx.hooks.onPhysicsStep(
			function(telemetry: TelemetrySnapshot, dt: number, out: PhysicsModifiers)
				local pressed = action:GetState() == true
				if pressed and reserve > 0.05 and telemetry.throttle > 0.2 then
					reserve = math.max(0, reserve - dt * 0.35)
					out.torqueMultiplier *= 1.35
				else
					reserve = math.min(1, reserve + dt * 0.12)
				end
			end
		)
	end,
}

return table.freeze(NitrousBoostPlugin)
