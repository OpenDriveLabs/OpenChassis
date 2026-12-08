--!strict

local Version = require("@self/Version")

export type CollisionMode = "None" | "KinematicSolid"

export type PhysicsModifiers = {
	torqueMultiplier: number,
	brakeBiasOffset: number,
	rideHeightOffsetMeters: number,
	extraForceWorld: vector?,
}

export type TelemetrySnapshot = {
	speedMs: number,
	engineRpm: number,
	gear: number,
	throttle: number,
	brake: number,
	steerAngleRad: number,
	absActive: boolean,
	tcsActive: boolean,
	escActive: boolean,
}

export type PluginCleanup = {
	add: (self: PluginCleanup, taskItem: (() -> ()) | RBXScriptConnection) -> (),
	clean: (self: PluginCleanup) -> (),
}

export type PluginContext = {
	vehicleId: string,
	tuneId: string,
	telemetry: TelemetrySnapshot,
	cleanup: PluginCleanup,
}

export type VehiclePlugin = {
	id: string,
	minCoreVersion: string,
	mount: (context: PluginContext) -> (),
}

local OpenChassisCore = {}
OpenChassisCore.Version = Version

return table.freeze(OpenChassisCore)
