--!strict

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

export type ScopeSummary = {
	count: number,
	meanMs: number,
	p50Ms: number,
	p95Ms: number,
	p99Ms: number,
	maxMs: number,
}

export type EngineStatsSnapshot = {
	physicsStepTimeSec: number,
	heartbeatTimeSec: number,
	frameTimeSec: number,
	dataSendKbps: number,
	dataReceiveKbps: number,
	contactsCount: number,
	primitivesCount: number,
	movingPrimitivesCount: number,
	totalMemoryMb: number,
	scriptMemoryMb: number,
	physicsCollisionMemoryMb: number,
	basePartsMemoryMb: number,
	luaHeapMb: number,
	gcInfoKb: number,
}

export type PerformanceBudgets = {
	localFrameP95Ms: number,
	localFrameP99Ms: number,
	remoteFrameP95Ms: number,
	networkKbpsPerVehicle: number,
	pureStepP95Ms: number,
}

export type BudgetCheckResult = {
	passed: boolean,
	violations: { string },
}

return table.freeze({})
